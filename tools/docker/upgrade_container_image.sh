#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/common.sh"
source "$PO_LIB/menu.sh"

usage() {
  cat <<EOF
${M[usage]}  $0 [--container-name NAME ... | --all] [--exclude NAME ...]
  [--unattended] [--dry-run] [--health-timeout N] [--state-dir DIR]
${M[image_help]}
  --unattended      ${M[assume]}
  --dry-run         ${M[no_remote]}
  --health-timeout  ${M[health]}
  --state-dir       ${M[state]} (/var/lib/penguinops/docker-update)
  --exclude         ${M[exclude]}
EOF
}

fail() { po_fail "$*"; }
api() {
  local method="$1" path="$2"
  shift 2
  curl --silent --show-error --fail --connect-timeout 10 --max-time 180 \
    --unix-socket "$socket" -X "$method" -H 'Content-Type: application/json' \
    "http://localhost${api_prefix}${path}" "$@"
}
encoded() { jq -rn --arg value "$1" '$value | @uri'; }
dc() { docker --host "$endpoint" "$@"; }

update_operation_state() {
  local stage="$1"
  [[ -n "$operation_dir" ]] || return 0
  jq -n --arg container "$current_name" --arg original_id "$current_id" \
    --arg replacement_id "$new_id" --arg image "$current_image" \
    --arg target_id "${image_ids[$current_image]:-}" --arg stage "$stage" \
    --argjson was_running "$was_running" \
    '{container:$container, original_id:$original_id, replacement_id:$replacement_id,
      image:$image, target_image_id:$target_id, stage:$stage, was_running:$was_running,
      updated_at:(now | todateiso8601)}' >"$operation_dir/state.json"
}

capture_failure_diagnostics() {
  local reason=replacement_failed state='{}'
  [[ -n "$operation_dir" ]] || return 0
  if (( removing_original )); then reason=original_removal_unconfirmed; fi
  if [[ -n "$new_id" ]]; then
    state=$(dc inspect "$new_id" 2>/dev/null | jq -c '.[0] | {
      id:.Id, image:.Image, state:{status:.State.Status, running:.State.Running,
      exit_code:.State.ExitCode, error:.State.Error, oom_killed:.State.OOMKilled,
      restart_count:.RestartCount, health:.State.Health}}' 2>/dev/null || printf '{}')
    dc logs --tail 100 "$new_id" >"$operation_dir/replacement.log" 2>&1 || true
    head -c 16384 "$operation_dir/replacement.log" >"$operation_dir/replacement.log.tmp" || true
    mv -f "$operation_dir/replacement.log.tmp" "$operation_dir/replacement.log" 2>/dev/null || true
  fi
  jq -n --arg reason "$reason" --argjson replacement "$state" \
    '{reason:$reason, captured_at:(now | todateiso8601), replacement:$replacement}' \
    >"$operation_dir/failure.json"
  po_warn "$current_name $PO_DOT $operation_dir"
}

health_wait_seconds() {
  local config="$1"
  jq -r '
    def seconds($value; $default):
      if ($value // 0) > 0 then (($value / 1000000000) | ceil) else $default end;
    (.[0].Config.Healthcheck // {}) as $h |
    seconds($h.StartPeriod; 0) +
      ((if ($h.Retries // 0) > 0 then $h.Retries else 3 end) *
       (seconds($h.Interval; 30) + seconds($h.Timeout; 30))) + 30
  ' <<<"$config"
}

# Keep configured mount options; explicitly reuse anonymous volumes from inspect.
make_payload() {
  jq --arg image "$1" '
    . as $c |
    (.HostConfig.Mounts // [] | map(. as $mount |
      if .Type == "volume" and ((.Source // "") == "") then
        .Source = ([$c.Mounts[]? | select(.Destination == $mount.Target) | .Name][0])
      else . end)) as $configured |
    [(.HostConfig.Binds // [])[] | split(":")[1]] as $bound |
    [$c.Mounts[]? | select(.Type == "volume" or .Type == "bind") |
      . as $m | select(($bound | index($m.Destination)) == null) |
      select(([$configured[].Target] | index($m.Destination)) == null) |
      {Type: .Type, Source: (if .Type == "volume" then .Name else .Source end),
       Target: .Destination, ReadOnly: (.RW | not)} +
      (if .Type == "bind" then {BindOptions: {Propagation: .Propagation}} else {} end)
    ] as $extra |
    .Config + {Image: $image,
      HostConfig: (.HostConfig | .Mounts = ($configured + $extra)),
      NetworkingConfig: {EndpointsConfig:
        (.NetworkSettings.Networks // {} | with_entries(.value |=
          {IPAMConfig, Links, Aliases, DriverOpts} | .value |= with_entries(select(.value != null))))}}
  ' "$inspect_file"
}

rollback() {
  local ok=0 net config
  [[ -n "$backup_id" ]] || return 0
  po_warn "${M[reverting]} $PO_DOT $current_name"
  if [[ -n "$new_id" ]]; then
    # Once removal starts the original may disappear even if the CLI reports failure.
    if (( removing_original )) ||
       ! dc inspect --type container "$backup_id" | jq -e --arg id "$backup_id" '.[0].Id == $id' >/dev/null ||
       ! dc rm -f "$new_id" >/dev/null; then
      fail "${M[recovery_failed]} $PO_DOT ID $new_id / $backup_id"
      update_operation_state 'recovery_pending' || true
      po_warn "$current_name $PO_DOT ${M[pending]}"
      return 1
    fi
    new_id=""
  fi
  if (( renamed )); then
    dc rename "$backup_id" "$current_name" >/dev/null || ok=1
  fi
  for net in "${disconnected[@]}"; do
    config=$(jq -c --arg net "$net" --arg id "$backup_id" '
      {Container: $id, EndpointConfig: (.NetworkSettings.Networks[$net] |
       {IPAMConfig, Links, Aliases, DriverOpts} | with_entries(select(.value != null)))}' "$inspect_file")
    api POST "/networks/$(encoded "$net")/connect" --data-binary "$config" >/dev/null || ok=1
  done
  if (( was_running )); then
    dc start "$backup_id" >/dev/null || ok=1
    if (( !ok )); then
      new_id="$backup_id"
      wait_ready || ok=1
      new_id=""
    fi
  fi
  if (( ok )); then
    fail "${M[recovery_failed]} $PO_DOT $current_name / $backup_id"
    update_operation_state 'recovery_pending' || true
    po_warn "$current_name $PO_DOT ${M[pending]}"
  else
    po_info "${M[restore]} $PO_DOT $current_name"
    po_warn "$current_name $PO_DOT ${M[reverted]} $PO_DOT $old_image"
    backup_id=""
    if [[ -n "$operation_dir" ]]; then
      mv -- "$operation_dir" "$state_dir/attempt-$(date +%s)-${current_name}-reverted" || return 1
    fi
    operation_dir=""
  fi
  return "$ok"
}

cleanup() {
  local status=$?
  trap - EXIT INT TERM
  if [[ -n "$backup_id" ]]; then rollback || status=1; fi
  [[ -z "$temp_dir" ]] || rm -rf -- "$temp_dir"
  exit "$status"
}

validate_container() {
  local reason
  reason=$(jq -r '
    if .Config.Labels["com.docker.swarm.service.name"] then "Swarm"
    elif .HostConfig.AutoRemove then "AutoRemove"
    elif ([.HostConfig.NetworkMode, .HostConfig.PidMode, .HostConfig.IpcMode] |
          any(. != null and startswith("container:"))) then "shared"
    elif ((.HostConfig.VolumesFrom // []) | length) > 0 then "VolumesFrom"
    elif .State.Paused or .State.Restarting or .State.Dead or .State.RemovalInProgress then "transient"
    else "" end' "$inspect_file")
  [[ -z "$reason" ]] || { fail "$current_name: ${M[blocked]} $PO_DOT ${M[$reason]:-$reason}"; return 1; }
  # A consumer may point at this container by ID or name.
  if jq -e --arg id "$current_id" --arg name "$current_name" '
    any(.[]; [.HostConfig.NetworkMode, .HostConfig.PidMode, .HostConfig.IpcMode][] |
      . == ("container:" + $id) or . == ("container:" + $name))' "$inventory_file" >/dev/null; then
    fail "$current_name $PO_DOT ${M[shared]}"
    return 1
  fi
}

wait_ready() {
  local started=$SECONDS state health has_health effective_timeout estimated
  state=$(dc inspect "$new_id") || return 1
  has_health=$(jq -r '.[0].Config.Healthcheck.Test // [] | (length > 0) and (.[0] != "NONE")' <<<"$state")
  effective_timeout=10
  if [[ "$has_health" == true ]]; then
    estimated=$(health_wait_seconds "$state") || return 1
    effective_timeout=${health_timeout:-$estimated}
    if [[ -n "$health_timeout" && "$health_timeout" -lt "$estimated" ]]; then
      po_warn "$current_name $PO_DOT ${M[short_timeout]} (${health_timeout}s < ${estimated}s)"
    fi
    po_info "$current_name $PO_DOT ${M[wait]} $PO_DOT ${effective_timeout}s (${M[estimate_time]}: ${estimated}s)"
  fi
  while true; do
    state=$(dc inspect "$new_id") || return 1
    [[ $(jq -r '.[0].State.Running' <<<"$state") == true ]] || return 1
    if [[ "$has_health" == true ]]; then
      health=$(jq -r '.[0].State.Health.Status // "starting"' <<<"$state")
      [[ "$health" != unhealthy ]] || return 1
      [[ "$health" != healthy ]] || return 0
      (( SECONDS - started < effective_timeout )) || return 1
    else
      [[ $(jq -r '.[0].RestartCount' <<<"$state") == 0 ]] || return 1
      (( SECONDS - started < 10 )) || return 0
    fi
    sleep 1
  done
}

recreate() {
  local target_image="$1" net response
  make_payload "$target_image" >"$temp_dir/create.json" || return 1
  [[ $(dc image inspect "$target_image" --format '{{.Id}}') == "${image_ids[$target_image]}" ]] || return 1
  backup_id=""; new_id=""; renamed=0; disconnected=()
  was_running=$(jq -r 'if .State.Running then 1 else 0 end' "$inspect_file")
  operation_dir="$state_dir/pending-${lock_key}-${current_name}"
  if ! mkdir "$operation_dir" || ! jq '{Id, Name, Image, Config:{Image:.Config.Image},
       State:{Running:.State.Running}, NetworkSettings:{Networks:.NetworkSettings.Networks}}' \
       "$inspect_file" >"$operation_dir/original.json"; then
    rm -rf -- "$operation_dir" 2>/dev/null || true
    operation_dir=""
    return 1
  fi
  backup_id="$current_id"
  update_operation_state 'prepared' || return 1
  if (( was_running )); then dc stop "$backup_id" >/dev/null || return 1; fi
  update_operation_state 'original_stopped' || return 1
  dc rename "$backup_id" "${current_name}.po-backup-${backup_id:0:12}" || return 1
  renamed=1
  update_operation_state 'original_renamed' || return 1
  while IFS= read -r net; do
    [[ "$net" != host && "$net" != none ]] || continue
    dc network disconnect "$net" "$backup_id" || return 1
    disconnected+=("$net")
  done < <(jq -r '.NetworkSettings.Networks // {} | keys[]' "$inspect_file")
  response=$(api POST "/containers/create?name=$(encoded "$current_name")" \
    --data-binary "@$temp_dir/create.json") || return 1
  new_id=$(jq -er '.Id' <<<"$response") || return 1
  update_operation_state 'replacement_created' || return 1
  [[ $(dc inspect "$new_id" --format '{{.Image}}') == "${image_ids[$target_image]}" ]] || return 1
  if (( was_running )); then
    dc start "$new_id" >/dev/null || return 1
    update_operation_state 'replacement_started' || return 1
    wait_ready || return 1
  fi
  update_operation_state 'removing_original' || return 1
  removing_original=1
  dc rm "$backup_id" >/dev/null || return 1
  backup_id=""; new_id=""; removing_original=0
  rm -rf -- "$operation_dir"
  operation_dir=""
}

main() {
  local all=0 unattended=0 dry=0 arg context version item image target_image
  local failures=0 updated=0 unchanged=0 excluded=0 total=0 reverted=0 recovery_pending=0
  local -a names=() excludes=() selected=() ids=()
  local -A seen=() pulled=() image_ids=() container_ids=() resolved=() skipped=()
  health_timeout=""
  state_dir="${PO_DOCKER_STATE_DIR:-/var/lib/penguinops/docker-update}"
  while (( $# )); do
    arg="$1"; shift
    case "$arg" in
      --all) all=1 ;;
      --unattended) unattended=1 ;;
      --dry-run) dry=1 ;;
      --container-name|--exclude|--health-timeout|--state-dir)
        if [[ $# == 0 || -z "$1" || "$1" == --* ]]; then fail "${M[arguments]} ($arg)"; return 2; fi
        if [[ "$arg" != --health-timeout && "$arg" != --state-dir && ! "${1#/}" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]; then
          fail "${M[invalid]} ($1)"; return 2
        fi
        case "$arg" in
          --container-name) names+=("${1#/}") ;;
          --exclude) excludes+=("${1#/}") ;;
          --health-timeout) health_timeout="$1" ;;
          --state-dir) state_dir="$1" ;;
        esac
        shift ;;
      --help|-h) usage; return 0 ;;
      *) fail "${M[arguments]} ($arg)"; return 2 ;;
    esac
  done
  if (( all && ${#names[@]} )); then fail "${M[arguments]} (--all / --container-name)"; return 2; fi
  if [[ -n "$health_timeout" ]] && ! po_validate_positive_integer "$health_timeout"; then fail "${M[invalid]} (--health-timeout)"; return 2; fi
  [[ "$state_dir" == /* ]] || { fail "${M[absolute]} (--state-dir)"; return 2; }
  if (( !all && ${#names[@]} == 0 )) && { (( unattended )) || [[ ! -t 0 ]]; }; then
    fail "${M[arguments]} (--all / --container-name)"; return 2
  fi
  if (( !dry && !unattended )) && [[ ! -t 0 ]]; then fail "${M[tty]} (--unattended)"; return 2; fi
  po_require_tools "${PO_ACTION_TOOLS[upgrade]}" || return 1
  if [[ -n "${DOCKER_CONTEXT:-}" || -z "${DOCKER_HOST:-}" ]]; then
    context=${DOCKER_CONTEXT:-$(docker context show)}
    endpoint=$(docker context inspect "$context" --format '{{.Endpoints.docker.Host}}') || return 1
  else endpoint="$DOCKER_HOST"; fi
  [[ "$endpoint" == unix:///* ]] || { fail "${M[local_only]} ($endpoint)"; return 1; }
  socket=$(readlink -f -- "${endpoint#unix://}") || return 1
  endpoint="unix://$socket"
  # --host is explicit; prevent DOCKER_CONTEXT from overriding daemon selection.
  unset DOCKER_CONTEXT
  dc info >/dev/null || { fail "${M[docker_socket]}"; return 1; }
  api_prefix=""
  version=$(api GET /version | jq -er '.ApiVersion') || return 1
  [[ "$version" =~ ^[0-9]+\.[0-9]+$ ]] || return 1
  api_prefix="/v$version"
  lock_key=$(printf '%s' "$socket" | sha256sum); lock_key=${lock_key%% *}
  umask 077
  if (( !dry )); then
    mkdir -p -- "$state_dir" || { fail "${M[failed]} $PO_DOT $state_dir"; return 1; }
    if [[ ! -O $state_dir || -L $state_dir || -L $state_dir/update-${lock_key}.lock ]] ||
        (( 8#$(stat -c %a -- "$state_dir") & 0022 )); then
      fail "${M[restrict_state]}"; return 1
    fi
    exec {lock_fd}>>"$state_dir/update-${lock_key}.lock" || return 1
    flock -n "$lock_fd" || { fail "${M[busy]}"; return 1; }
  fi
  local -a pending_operations=("$state_dir"/pending-"$lock_key"-*)
  if [[ -e "${pending_operations[0]}" ]]; then
    fail "${M[pending]} $PO_DOT ${pending_operations[0]}"
    fail "${M[pending_hint]}"
    return 1
  fi
  temp_dir=$(mktemp -d); chmod 700 "$temp_dir"
  inventory_file="$temp_dir/inventory.json"; inspect_file="$temp_dir/inspect.json"
  dc ps -aq --no-trunc >"$temp_dir/ids" || return 1
  mapfile -t ids <"$temp_dir/ids"
  if (( ${#ids[@]} )); then dc inspect --type container "${ids[@]}" >"$inventory_file" || return 1
  else printf '[]\n' >"$inventory_file"; fi
  local name id
  jq -r '.[] | [(.Name | ltrimstr("/")), .Id] | @tsv' "$inventory_file" >"$temp_dir/targets" || return 1
  while IFS=$'\t' read -r name id; do
    container_ids[$name]=$id
    resolved[$name]=$name
    selected+=("$name")
  done <"$temp_dir/targets"
  # Resolve names and unique ID prefixes against the same inventory before confirmation.
  for item in "${names[@]}" "${excludes[@]}"; do
    [[ -z ${resolved[$item]:-} ]] || continue
    for name in "${!container_ids[@]}"; do
      [[ ${container_ids[$name]} == "$item"* ]] || continue
      [[ -z ${resolved[$item]:-} ]] || { fail "${M[invalid]} ($item)"; return 1; }
      resolved[$item]=$name
    done
  done
  for item in "${excludes[@]}"; do skipped[${resolved[$item]:-$item}]=1; done
  if (( all )); then names=("${selected[@]}")
  elif (( ${#names[@]} == 0 )); then
    (( ${#selected[@]} )) || { po_info "${M[docker_empty]}"; return 0; }
    po_pick_item item selected "${M[one]}" "${M[screen_pick_container]}" '' "${M[nav_containers]}" || return $?
    [[ -n $item ]] || return 0
    names=("$item")
  fi
  selected=()
  for item in "${names[@]}"; do
    item=${resolved[$item]:-$item}
    [[ -z "${seen[$item]:-}" ]] || continue
    seen[$item]=1
    if [[ -n ${skipped[$item]:-} ]]; then excluded=$((excluded+1)); else selected+=("$item"); fi
  done
  po_info "${M[selected]} ${#selected[@]} $PO_DOT ${M[excluded]} $excluded"
  printf '  %s\n' "${selected[@]}"
  if (( ${#selected[@]} == 0 )); then return 0; fi
  if (( !dry && !unattended )); then
    po_confirm_action "${M[recreate]}" || return 1
  fi
  for current_name in "${selected[@]}"; do
    total=$((total+1))
    current_id=${container_ids[$current_name]:-}
    if [[ -z $current_id ]] || ! dc inspect --type container "$current_id" |
        jq -e --arg id "$current_id" --arg name "/$current_name" '.[0] | select(.Id == $id and .Name == $name)' >"$inspect_file"; then
      fail "$current_name $PO_DOT ${M[not_found]}"; failures=$((failures+1)); continue
    fi
    if ! validate_container; then failures=$((failures+1)); continue; fi
    image=$(jq -r '.Config.Image' "$inspect_file"); current_image="$image"
    old_image=$(jq -r '.Image' "$inspect_file")
    # local/ is the naming convention for images built on this host.
    if [[ "$image" == local/* ]]; then
      po_info "$current_name $PO_DOT ${M[local_image]} ($image)"
      unchanged=$((unchanged+1)); continue
    fi
    if [[ "$image" == sha256:* || "$image" =~ ^[a-f0-9]{64}$ ]]; then
      po_info "$current_name $PO_DOT ${M[local_image]} ($image)"
      unchanged=$((unchanged+1)); continue
    fi
    if (( dry )); then
      po_info "$current_name $PO_DOT ${M[simulate]} ($image)"
      continue
    fi
    if [[ -z "${pulled[$image]:-}" ]]; then
      pulled[$image]=failed
      if dc pull "$image" </dev/null && target_image=$(dc image inspect "$image" --format '{{.Id}}'); then
        pulled[$image]=ok; image_ids[$image]="$target_image"
      fi
    fi
    if [[ "${pulled[$image]}" != ok ]]; then
      fail "$current_name $PO_DOT ${M[pull]} ($image)"; failures=$((failures+1)); continue
    fi
    target_image=${image_ids[$image]}
    if [[ "$target_image" == "$old_image" ]]; then
      po_info "$current_name $PO_DOT ${M[unchanged]}"; unchanged=$((unchanged+1)); continue
    fi
    # Preserve the tag in Config.Image so subsequent runs can discover updates.
    if recreate "$image"; then
      po_ok "$current_name $PO_DOT ${M[updated]} ($target_image)"; updated=$((updated+1))
    else
      fail "$current_name $PO_DOT ${M[failed]}"; failures=$((failures+1))
      capture_failure_diagnostics || true
      if ! rollback; then
        # Do not overwrite recovery state by processing another container.
        fail "${M[stop_batch]}"
        recovery_pending=$((recovery_pending+1)); backup_id=""; break
      fi
      reverted=$((reverted+1))
    fi
  done
  (( !dry )) || po_info "${M[simulate]} $PO_DOT ${M[no_remote]}"
  if [[ -t 1 ]]; then
    po_section "${M[summary]}"
    po_result_count "$total" "${M[examined]}"
    po_result_count "$updated" "${M[updated]}" "$PO_COLOR_OK"
    po_result_count "$unchanged" "${M[unchanged]}"
    po_result_count "$excluded" "${M[excluded]}"
    po_result_count "$reverted" "${M[reverted]}" "$PO_COLOR_WARN"
    po_result_count "$recovery_pending" "${M[pending]}" "$PO_COLOR_FAIL"
    po_result_count "$failures" "${M[failed]}" "$PO_COLOR_FAIL"
  else
    po_info "${M[summary]} $PO_DOT ${M[examined]}=$total  ${M[updated]}=$updated  ${M[unchanged]}=$unchanged  ${M[reverted]}=$reverted  ${M[pending]}=$recovery_pending  ${M[failed]}=$failures  ${M[excluded]}=$excluded"
  fi
  (( failures == 0 ))
}

temp_dir=""; backup_id=""; new_id=""; operation_dir=""; renamed=0; was_running=0; removing_original=0
state_dir=""; current_image=""; old_image=""; lock_key=""
declare -a disconnected=()
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  main "$@"
fi
