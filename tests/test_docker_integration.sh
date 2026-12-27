#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Opt-in integration test: owns a disposable daemon, never the host Docker socket.
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $EUID == 0 ]] || { echo 'Root is required to start the isolated daemon.' >&2; exit 1; }
for dependency in dockerd docker jq curl flock; do command -v "$dependency" >/dev/null; done
test_dir=$(mktemp -d /tmp/po-docker-integration.XXXXXX)
daemon_pid=""
cleanup_integration() {
  local code=$?
  trap - EXIT INT TERM
  if [[ -n "$daemon_pid" ]]; then
    kill "$daemon_pid" 2>/dev/null || true
    wait "$daemon_pid" || true
  fi
  if (( code != 0 )); then tail -60 "$test_dir/daemon.log" >&2; fi
  rm -rf -- "$test_dir"
  exit "$code"
}
trap cleanup_integration EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
unset DOCKER_CONTEXT DOCKER_TLS_VERIFY DOCKER_CERT_PATH
export DOCKER_HOST="unix://$test_dir/docker.sock"
export DOCKER_CONFIG="$test_dir/client"
mkdir -p "$DOCKER_CONFIG"
printf '{"features":{"containerd-snapshotter":false}}\n' >"$test_dir/daemon.json"
dockerd --config-file "$test_dir/daemon.json" --host "$DOCKER_HOST" \
  --data-root "$test_dir/data" --exec-root "$test_dir/exec" --pidfile "$test_dir/daemon.pid" \
  --bridge none --iptables=false --ip6tables=false --ip-forward=false --ip-masq=false \
  --storage-driver vfs >"$test_dir/daemon.log" 2>&1 &
daemon_pid=$!
ready=0
for ((attempt=0; attempt<30; attempt++)); do
  if docker info >/dev/null 2>&1; then ready=1; break; fi
  kill -0 "$daemon_pid" 2>/dev/null || break
  sleep 1
done
(( ready )) || { echo 'The isolated Docker daemon did not start.' >&2; exit 1; }
test_image=docker.io/library/busybox:1.37
docker pull "$test_image"
new_image=$(docker image inspect "$test_image" --format '{{.Id}}')
docker create --name seed --network none "$test_image" sleep 600 >/dev/null
docker commit --change 'LABEL po.test.old=true' seed "$test_image" >/dev/null
docker rm seed >/dev/null
mkdir "$test_dir/config"
printf 'config\n' >"$test_dir/config/value"
docker run -d --name active --network none --label com.docker.compose.project=po-test \
  --restart unless-stopped --volume po-test-data:/data --volume /cache \
  --mount "type=bind,source=$test_dir/config,target=/config,readonly" \
  --health-cmd 'test -f /data/value' --health-interval 1s --health-timeout 1s \
  "$test_image" sh -c 'echo keep >/data/value; sleep 600' >/dev/null
docker create --name stopped --network none "$test_image" sleep 600 >/dev/null
old_id=$(docker inspect active --format '{{.Id}}')
anonymous=$(docker inspect active | jq -r '.[0].Mounts[] | select(.Destination == "/cache") | .Name')
bash "$PROJECT_ROOT/tools/docker/upgrade_container_image.sh" --all --dry-run
[[ $(docker inspect active --format '{{.Id}}') == "$old_id" ]]
bash "$PROJECT_ROOT/tools/docker/upgrade_container_image.sh" --container-name "$old_id" --exclude active --unattended
[[ $(docker inspect active --format '{{.Id}}') == "$old_id" ]]
bash "$PROJECT_ROOT/tools/docker/upgrade_container_image.sh" --all --unattended --health-timeout 30
[[ $(docker inspect active --format '{{.Image}}') == "$new_image" ]]
[[ $(docker inspect stopped --format '{{.Image}}') == "$new_image" ]]
[[ $(docker inspect stopped --format '{{.State.Running}}') == false ]]
[[ $(docker inspect active --format '{{.State.Health.Status}}') == healthy ]]
[[ $(docker inspect active | jq -r '.[0].Mounts[] | select(.Destination == "/cache") | .Name') == "$anonymous" ]]
[[ $(docker exec active cat /data/value) == keep ]]
[[ $(docker exec active cat /config/value) == config ]]
new_id=$(docker inspect active --format '{{.Id}}')
bash "$PROJECT_ROOT/tools/docker/upgrade_container_image.sh" --all --unattended
[[ $(docker inspect active --format '{{.Id}}') == "$new_id" ]]
printf 'Docker integration: OK\n'
