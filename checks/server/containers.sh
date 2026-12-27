#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_containers_docker() {
  po_server_section containers_docker
  po_server_cmd containers_01 "docker ps" 'docker'
  po_server_cmd containers_02 "docker ps -a" 'docker'
  po_server_cmd containers_03 "docker stats --no-stream" 'docker'
  po_server_cmd containers_04 "docker system df" 'docker'
  po_server_cmd containers_05 "docker network ls" 'docker'
  po_server_cmd containers_06 "docker volume ls" 'docker'
  po_server_cmd containers_07 "docker compose ls" 'docker compose'
  po_server_cmd containers_08 "docker events --since 1h --until 0s" 'docker'
  po_server_cmd containers_09 "names=\$(docker ps --format '{{.Names}}') && for c in \$names; do echo \"### \$c\"; docker logs --tail 80 \"\$c\"; done" 'docker'
  po_server_cmd containers_10 "docker ps --filter 'status=restarting'" 'docker'
}

run_server_containers_podman() {
  po_server_section containers_podman
  po_server_cmd containers_11 "podman ps" 'podman'
  po_server_cmd containers_12 "podman ps -a" 'podman'
  po_server_cmd containers_13 "podman pod ps" 'podman'
  po_server_cmd containers_14 "podman system df" 'podman'
}

run_server_containers_suite() {
  run_server_containers_docker
  run_server_containers_podman
}
