#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

po_docker_security_evaluate() {
  # Input is inspect JSON. Only selected fields leave jq; never print Env or labels.
  jq -r --arg privileged "${M[privileged]}" --arg host_mode "${M[host_mode]}" --arg docker_root "${M[docker_root]}" --arg docker_caps "${M[docker_caps]}" --arg sensitive "${M[sensitive]}" --arg docker_port "${M[docker_port]}" --arg docker_safe "${M[docker_safe]}" '.[] | (.Name | ltrimstr("/")) as $n |
    (.Config.User // "" | split(":")[0] // "") as $user |
    ([
      (if .HostConfig.Privileged then $privileged else empty end),
      (if .HostConfig.NetworkMode == "host" then $host_mode else empty end),
      (if $user == "" or $user == "root" or $user == "0"
        then $docker_root else empty end),
      (if (.HostConfig.CapAdd // [] | length) > 0 then $docker_caps + " " + (.HostConfig.CapAdd | join(",")) else empty end),
      (.Mounts[]? | select((.Source | test("(^/$|^/(etc|proc|sys|dev)(/|$)|^/var/lib/docker(/|$)|docker.sock$)"))) |
        $sensitive + " " + .Source + " -> " + .Destination + (if .RW then " (rw)" else " (ro)" end)),
      (.HostConfig.PortBindings // {} | to_entries[] | .key as $port | .value[]? |
        $docker_port + " " + $port + " @ " + (.HostIp // "" | if . == "" then "0.0.0.0" else . end) + ":" + .HostPort)
    ]) as $findings |
    if ($findings | length) == 0 then [$n,"ADEQUADO",$docker_safe] | @tsv
    else [$n,"ATENCAO",($findings | join("; "))] | @tsv end'
}

run_docker_security_check() {
  local ids output findings name status message exception endpoint context
  local -a container_ids=()
  po_sec_clear_area Docker
  po_section "${M[security]} Docker"
  if ! po_command_exists docker; then po_sec_result docker 'NAO APLICAVEL' Docker "${M[not_found]} $PO_DOT Docker CLI"; return 0; fi
  if ! po_command_exists jq; then po_sec_result docker 'NAO VERIFICADO' Docker "${M[missing]} $PO_DOT jq"; return 0; fi
  if ! docker info >/dev/null 2>&1; then
    # sudo changes HOME and can select a different daemon. Preserve the user
    # socket, and never silently fall back from a remote context to local Docker.
    if [[ -n "${DOCKER_HOST:-}" && -z "${DOCKER_CONTEXT:-}" ]]; then
      endpoint="$DOCKER_HOST"
    else
      context=$(docker context show 2>/dev/null) || context=''
      endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}' "$context" 2>/dev/null) || endpoint=''
    fi
    if [[ "$endpoint" != unix:///* ]]; then
      po_sec_result docker 'NAO VERIFICADO' Docker "${M[docker_socket]}"
      return 0
    fi
    po_sec_privilege "Docker" || { po_sec_result docker 'NAO VERIFICADO' Docker "${M[docker_socket]}"; return 0; }
    PO_SEC_DOCKER_ENDPOINT="$endpoint"
    PO_SEC_DOCKER_SUDO=1
  else PO_SEC_DOCKER_SUDO=0; fi
  if ! ids=$(po_sec_docker ps -aq); then po_sec_result docker 'NAO VERIFICADO' Docker "${M[failed]} $PO_DOT docker ps"; return 0; fi
  if [[ -z "$ids" ]]; then po_sec_result docker ADEQUADO Docker "${M[docker_empty]}"; return 0; fi
  mapfile -t container_ids <<<"$ids"
  if ! output=$(po_sec_docker inspect "${container_ids[@]}" 2>/dev/null); then
    po_sec_result docker 'NAO VERIFICADO' Docker "${M[failed]} $PO_DOT docker inspect"; return 0
  fi
  if ! findings=$(po_docker_security_evaluate <<<"$output"); then po_sec_result docker 'NAO VERIFICADO' Docker "${M[failed]} $PO_DOT JSON"; return 0; fi
  unset output
  while IFS=$'\t' read -r name status message; do
    po_sec_result "docker-$name" "$status" Docker "$name: $message"
  done <<<"$findings"
  po_info "${M[fw_docker]}"
  po_info "${M[docker_limit]}"
  if po_sec_ask "${M[docker_review]}"; then
    po_sec_read name "${M[name]} $PO_ARROW " || return 0
    if [[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ && -n "${PO_SEC_STATUS[docker-$name]:-}" ]]; then
      po_sec_read exception "${M[reason]} $PO_ARROW " || return 0
      if [[ -n "$exception" ]]; then PO_SEC_ACTIONS["docker-$name"]="$exception"; fi
    else po_warn "${M[not_found]}"; fi
  fi
}

po_sec_docker() {
  if (( PO_SEC_DOCKER_SUDO )); then po_run_as_root docker --host "$PO_SEC_DOCKER_ENDPOINT" "$@"; else docker "$@"; fi
}
