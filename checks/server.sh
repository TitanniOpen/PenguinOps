#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/lib/common.sh"
source "$PROJECT_ROOT/lib/menu.sh"

PO_MODULES=(incident logs services network storage resources processes users containers web databases)
declare -A PO_GROUPS=(
  [incident]="quick follow" [logs]="essential auth apps space cleanup"
  [services]="systemd common details" [network]="ports local firewall"
  [storage]="mounts usage large health" [resources]="capacity usage pressure"
  [processes]="tree limits" [users]="sessions accounts ssh_cron"
  [containers]="docker podman" [web]="servers tls logs" [databases]="postgresql mysql redis"
)
for module_name in "${PO_MODULES[@]}"; do
  # shellcheck source=/dev/null
  source "$SCRIPT_DIR/server/$module_name.sh"
done

PO_SERVER_EXECUTE=0
PO_SERVER_CONTINUE_ON_ERROR=1
PO_SERVER_EFFECT_FILTER_EXPLICIT=0
PO_SERVER_PRIVILEGE_FILTER=all
PO_SERVER_EFFECT_FILTER=all
PO_SEARCH=''
PO_FAVORITES_ONLY=0
declare -A PO_FAVORITES=()
po_server_reset_command_list() {
  PO_SERVER_IDS=() PO_SERVER_CMD_SECTIONS=() PO_SERVER_CMD_COMMANDS=() PO_SERVER_CMD_TOOLS=()
  PO_SERVER_CMD_DESCRIPTIONS=() PO_SERVER_CMD_PRIVILEGES=() PO_SERVER_CMD_EFFECTS=() PO_SERVER_CMD_PURPOSES=()
}
po_server_section() { PO_SERVER_CURRENT_SECTION=$1; }
po_server_cmd() {
  local key=$1 command=$2 tools=$3 purpose=${4:-why_${1%_*}} privilege=${5:-user} effect=${6:-read} search
  [[ $command != sudo\ * ]] || privilege=sudo
  if [[ $privilege == sudo ]]; then tools+=' elevated'; fi
  [[ $PO_SERVER_PRIVILEGE_FILTER == all || $PO_SERVER_PRIVILEGE_FILTER == "$privilege" ]] || return 0
  [[ $PO_SERVER_EFFECT_FILTER == all || $PO_SERVER_EFFECT_FILTER == "$effect" ]] || return 0
  [[ $PO_FAVORITES_ONLY == 0 || -n ${PO_FAVORITES[$key]:-} ]] || return 0
  if [[ $PO_SERVER_CURRENT_SECTION == incident_follow ]]; then purpose=why_live; fi
  search="$key $PO_SERVER_CURRENT_SECTION ${M[$key]} ${M[${key%_*}]} ${M[$PO_SERVER_CURRENT_SECTION]} ${M[$purpose]} $command"
  [[ ${search,,} == *"${PO_SEARCH,,}"* ]] || return 0
  PO_SERVER_IDS+=("$key")
  PO_SERVER_CMD_SECTIONS+=("${M[$PO_SERVER_CURRENT_SECTION]}")
  PO_SERVER_CMD_DESCRIPTIONS+=("${M[$key]}")
  PO_SERVER_CMD_COMMANDS+=("$command")
  PO_SERVER_CMD_TOOLS+=("$tools")
  PO_SERVER_CMD_PURPOSES+=("${M[$purpose]}")
  PO_SERVER_CMD_PRIVILEGES+=("$privilege")
  PO_SERVER_CMD_EFFECTS+=("$effect")
}

po_server_collect_group() {
  local module=$1 group=$2
  po_server_reset_command_list
  [[ " ${PO_MODULES[*]} " == *" $module "* && " ${PO_GROUPS[$module]} " == *" $group "* ]] || return 1
  [[ $group != large ]] || group=large_scan
  "run_server_${module}_$group"
}
po_server_collect_module() {
  local part
  po_server_reset_command_list
  if [[ $1 == all ]]; then
    for part in "${PO_MODULES[@]}"; do "run_server_${part}_suite"; done
  elif [[ $1 =~ ^[a-z]+$ && " ${PO_MODULES[*]} " == *" $1 "* ]]; then
    "run_server_${1}_suite"
  else po_fail "${M[arguments]} ($1)"; return 1; fi
}

po_server_print_command_detail() {
  local i=$1
  po_render_command_detail "$((i+1))" "${PO_SERVER_CMD_DESCRIPTIONS[i]}" "${PO_SERVER_CMD_SECTIONS[i]}" \
    "${PO_SERVER_CMD_PURPOSES[i]}" "${2:-${PO_SERVER_CMD_COMMANDS[i]}}" "${PO_SERVER_CMD_PRIVILEGES[i]}" "${PO_SERVER_CMD_EFFECTS[i]}"
}

po_server_log_query() {
  case "$1" in
    journalctl\ *--no-pager*|dmesg\ *|tail\ *' /var/log/'*|*'docker logs --tail '*) return 0 ;;
    *) return 1 ;;
  esac
}

po_server_highlight_log() {
  local field='(^|[:=]|\[)' end='($|[[:space:]:,]|\])'
  local error='(ERROR|FATAL|CRITICAL)' warning='(WARN|WARNING)'
  [[ -n $PO_COLOR_RESET ]] || { cat; return; }
  # In prose require uppercase. Fields like [error] and level=warn are explicit.
  LC_ALL=C sed -uE -e '/\x1b/b' -e ':more' \
    -e "s/$field$error$end/\1${PO_COLOR_FAIL}\2${PO_COLOR_RESET}\3/gI" \
    -e "s/$field$warning$end/\1${PO_COLOR_WARN}\2${PO_COLOR_RESET}\3/gI" \
    -e "s/([[:space:]])$error$end/\1${PO_COLOR_FAIL}\2${PO_COLOR_RESET}\3/g" \
    -e "s/([[:space:]])$warning$end/\1${PO_COLOR_WARN}\2${PO_COLOR_RESET}\3/g" -e 't more'
}

po_server_run_command_body() {
  local description=$1 command=$2 privilege=${3:-user} effect=${4:-read} status=0 start=$SECONDS
  local -a run=()
  if [[ $effect == change ]]; then
    po_warn "${M[warning]}"
    if [[ ${5:-} == logs_32 ]]; then
      # The menu already asked once for the selected batch.
      [[ ${6:-} == reviewed ]] || po_ask_yes_no "${M[run]}"
    else
      po_confirm_critical_action "$description" "$command"
    fi || { po_info "${M[cancelled]}"; return 0; }
  fi
  if [[ $privilege == sudo ]]; then
    if ! po_require_sudo "$description"; then
      po_warn "${M[denied]}"
      [[ $PO_SERVER_CONTINUE_ON_ERROR == 1 ]]; return
    fi
    if ! po_is_root; then run=(sudo --); fi
    command=${command/#sudo -u postgres /runuser -u postgres -- }
    command=${command/#sudo /}
    command=${command//; sudo /; }
    command=${command//&& sudo /\&\& }
  fi
  po_section "$description"
  if [[ -t 1 ]]; then po_rule; fi
  run+=(env -u BASH_ENV)
  if [[ $command == *' | head -n '* ]]; then
    # head can close the pipe early. Ignore upstream SIGPIPE without hiding other errors.
    run+=(--default-signal=PIPE)
    command+=' || {
      for rc in "${PIPESTATUS[@]}"; do (( rc == 0 || rc == 141 )) || exit "$rc"; done
      exit "$rc"
    }'
  fi
  run+=(bash --noprofile --norc -o pipefail)
  if (( !PO_SERVER_CONTINUE_ON_ERROR )); then run+=(-e); fi
  run+=(-c "$command")
  if [[ -n $PO_COLOR_RESET && $effect == read ]] && po_server_log_query "$command" && po_command_exists sed; then
    "${run[@]}" | po_server_highlight_log || status=$?
  else
    "${run[@]}" || status=$?
  fi
  if [[ -t 1 ]]; then po_run_result "$status" "$((SECONDS-start))"
  elif (( status == 0 )); then po_ok "${M[done]} $PO_DOT $((SECONDS-start))s"
  elif (( status == 130 )); then po_info "${M[cancelled]}"
  else po_warn "${M[failed]} ($status) $PO_DOT $description"; fi
  (( status == 0 || status == 130 || PO_SERVER_CONTINUE_ON_ERROR ))
}
po_server_live() { [[ $1 == incident_1[1-5] ]]; }

# Keep unavailable entries in the catalog and exclude them only from this selection.
po_server_preflight() {
  local i tool
  local -a missing needed=()
  local -A seen=()
  for i in "$@"; do
    if po_server_live "${PO_SERVER_IDS[i]}" && [[ $PO_DEP_MODE == cli || $# -gt 1 ]]; then continue; fi
    po_missing_tools missing "${PO_SERVER_CMD_TOOLS[i]}"
    (( ${#missing[@]} )) || continue
    blocked[i]=1
    for tool in "${missing[@]}"; do
      [[ -z ${seen[$tool]:-} ]] || continue
      needed+=("$tool")
      seen[$tool]=1
    done
    if [[ $PO_DEP_MODE == cli ]] && (( !PO_SERVER_CONTINUE_ON_ERROR )); then break; fi
  done
  if (( ${#needed[@]} )) && po_offer_install "${needed[@]}"; then
    for i in "${!blocked[@]}"; do
      if po_tools_available "${PO_SERVER_CMD_TOOLS[i]}"; then unset 'blocked[i]'
      else po_warn "${M[missing]} $PO_DOT ${PO_SERVER_CMD_DESCRIPTIONS[i]}"; fi
    done
  fi
}

po_server_run_module() {
  local i ran=0
  local -a blocked=()
  po_server_collect_module "$1" || return 1
  if (( ! ${#PO_SERVER_IDS[@]} )); then po_info "${M[no_results]}"; fi
  if (( PO_SERVER_EXECUTE )); then po_server_preflight "${!PO_SERVER_IDS[@]}"; fi
  for i in "${!PO_SERVER_IDS[@]}"; do
    po_server_print_command_detail "$i"
    if (( PO_SERVER_EXECUTE )); then
      if po_server_live "${PO_SERVER_IDS[i]}"; then po_info "${M[skip_live]}"; continue; fi
      if [[ -v blocked[i] ]]; then
        po_warn "${M[skip]} $PO_DOT ${M[tag_unavailable]}"
        (( PO_SERVER_CONTINUE_ON_ERROR )) || return 1
        continue
      fi
      ran=1
      po_server_run_command_body "${PO_SERVER_CMD_DESCRIPTIONS[i]}" "${PO_SERVER_CMD_COMMANDS[i]}" \
        "${PO_SERVER_CMD_PRIVILEGES[i]}" "${PO_SERVER_CMD_EFFECTS[i]}" "${PO_SERVER_IDS[i]}" || return 1
    fi
  done
  (( ran || ! ${#blocked[@]} ))
}

po_server_parse_command_selection() {
  local token raw=${1//,/ } index
  local -a tokens=()
  PO_SERVER_SELECTED_INDEXES=()
  read -r -a tokens <<<"$raw"
  for token in "${tokens[@]}"; do
    [[ $token =~ ^[0-9]{1,6}$ ]] || return 1
    index=$((10#$token-1))
    (( index >= 0 && index < ${#PO_SERVER_IDS[@]} )) || return 1
    if [[ " ${PO_SERVER_SELECTED_INDEXES[*]} " != *" $index "* ]]; then PO_SERVER_SELECTED_INDEXES+=("$index"); fi
  done
  (( ${#PO_SERVER_SELECTED_INDEXES[@]} > 0 ))
}

po_server_execute_selection() {
  local i key unit root depth limit size mounts=n configured=0 value ask=0 PO_DEP_MODE=menu
  local -a prepared=() blocked=()
  po_server_preflight "$@"
  for i in "$@"; do
    key=${PO_SERVER_IDS[i]}
    if po_server_live "$key" && (( $# > 1 )); then
      po_info "${M[skip_live]} $PO_DOT ${M[$key]}"
      continue
    fi
    if [[ -v blocked[i] ]]; then
      po_warn "${M[skip]} $PO_DOT ${M[$key]} [${M[tag_unavailable]}]"
      (( PO_SERVER_CONTINUE_ON_ERROR )) || break
      continue
    fi
    prepared[i]=${PO_SERVER_CMD_COMMANDS[i]}
    if [[ ${PO_SERVER_CMD_EFFECTS[i]} == read || $key == logs_32 || -n $PO_CONFIRM_FLAG ]]; then ask=1; fi
    case "$key" in
      incident_12)
        po_field unit "${M[service]}" || return 0
        [[ $unit =~ ^[[:alnum:]_][[:alnum:]_.@:-]*$ ]] || return 1
        prepared[i]="sudo journalctl -u $unit -f" ;;
      storage_14|storage_15)
        if (( !configured )); then
          po_field root "${M[source]}" / && po_field depth "${M[depth]}" 2 &&
            po_field limit "${M[limit]}" 30 && po_field size "${M[minimum]}" 500M || return 0
          if po_ask_yes_no "${M[mounts]}"; then mounts=s; fi
          po_storage_commands "$root" "$depth" "$limit" "$size" "$mounts" || return 1
          configured=1
        fi
        if [[ $key == storage_14 ]]; then prepared[i]=$PO_DU; else prepared[i]=$PO_FIND; fi ;;
      logs_29)
        po_field value "${M[retention]}" "${PO_LOG_VACUUM_TIME:-14d}" || return 0
        [[ $value =~ ^[1-9][0-9]*[smhdw]$ ]] || return 1
        prepared[i]="sudo journalctl --disk-usage && sudo journalctl --vacuum-time=$value && sudo journalctl --disk-usage" ;;
      logs_30)
        po_field value "${M[size]}" "${PO_LOG_VACUUM_SIZE:-500M}" || return 0
        [[ $value =~ ^[1-9][0-9]*[KMGT]?$ ]] || return 1
        prepared[i]="sudo journalctl --disk-usage && sudo journalctl --vacuum-size=$value && sudo journalctl --disk-usage" ;;
    esac
    po_server_print_command_detail "$i" "${prepared[i]}"
  done
  if (( ask )) && ! po_ask_yes_no "${M[run]}"; then po_info "${M[cancelled]}"; po_pause; return 0; fi
  for i in "$@"; do
    [[ -v prepared[i] ]] || continue
    if po_server_live "${PO_SERVER_IDS[i]}"; then trap ':' INT; fi
    po_server_run_command_body "${PO_SERVER_CMD_DESCRIPTIONS[i]}" "${prepared[i]}" \
      "${PO_SERVER_CMD_PRIVILEGES[i]}" "${PO_SERVER_CMD_EFFECTS[i]}" "${PO_SERVER_IDS[i]}" reviewed || { trap - INT; break; }
    trap - INT
  done
  po_pause
}

po_server_command_selection_loop() {
  local choice i key tags offset=0 total=${#PO_SERVER_IDS[@]} page last available counter
  local current=${M[catalog]} purpose=${M[screen_catalog]} meta=''
  local -a parents=("${M[server]}")
  if (( PO_FAVORITES_ONLY )); then current=${M[favorites]} purpose=${M[screen_favorites]}
  elif [[ $PO_SEARCH == containers_docker || $PO_SEARCH == containers_podman ]]; then
    parents+=("${M[containers]}")
    current=${M[$PO_SEARCH]} purpose=${M[screen_$PO_SEARCH]}
  elif [[ -n $PO_SEARCH ]]; then
    current=${M[search]} purpose=${M[screen_find]} meta="$PO_ARROW $PO_SEARCH"
  elif (( $# )); then
    current=${M[$1]} purpose=${M[why_$1]:-${M[screen_catalog]}}
    if (( $# > 1 )); then
      parents+=("$current")
      current=${M[$2]} purpose=${M[screen_$2]:-$purpose}
      if [[ $2 == incident_follow ]]; then purpose=${M[why_live]}; fi
    fi
  fi
  if (( !total )); then
    if [[ -t 1 ]]; then po_menu_header "$current" "$purpose" "$meta" "${parents[@]}"; fi
    po_info "${M[no_results]}"; po_pause; return 0
  fi
  while true; do
    po_width
    if [[ -t 1 ]] && (( PO_WIDTH >= 8 )); then
      # Use the widest counter to keep the page size stable across digit changes.
      po_header_frame "$current" "$purpose" "${meta:+$meta }($total-$total / $total)" "${parents[@]}" >/dev/null
      available=$((PO_HEIGHT-PO_HEADER_ROWS-5))
      page=$((available / (PO_WIDTH < 42 ? 3 : PO_WIDTH < 80 ? 2 : 1)))
    else page=$(( (PO_HEIGHT-9) / (PO_WIDTH < 64 ? 3 : PO_WIDTH < 80 ? 2 : 1) )); fi
    if (( page < 1 )); then page=1; fi
    po_menu_resume "$page" "$total"
    last=$((offset+page))
    if (( last > total )); then last=$total; fi
    counter="($((offset+1))-$last / $total)"
    if [[ ! -t 1 ]]; then counter=" $counter"; fi
    po_menu_header "$current" "$purpose" "${meta:+$meta }$counter" "${parents[@]}"
    for ((i=offset; i<last; i++)); do
      key=${PO_SERVER_IDS[i]}
      tags=${PO_SERVER_CMD_EFFECTS[i]}
      case "$key" in logs_29|logs_30) tags=delete ;; logs_31) tags=simulate ;; esac
      if [[ ${PO_SERVER_CMD_PRIVILEGES[i]} == sudo ]]; then tags="sudo $tags"; fi
      if po_server_live "$key"; then tags+=" live"; fi
      if ! po_tools_available "${PO_SERVER_CMD_TOOLS[i]}"; then tags+=" unavailable"; fi
      po_menu_row "$((i+1))" "${PO_FAVORITES[$key]:-}${M[$key]}" "$tags"
    done
    if (( !PO_HEADER_ROWS || PO_HEIGHT >= 24 )); then po_menu_line; fi
    printf '%s (1,3)' "${M[choose_many]}"
    po_menu_line
    po_menu_keys all mark_favorite
    if (( page < total )); then po_menu_keys previous next back
    else po_menu_back; fi
    po_choice choice || return 0
    if po_menu_turn "$page" "$total"; then continue; fi
    case "${choice^^}" in
      0|'') return 0 ;;
      "${M[key_all]}"|"${M[all]^^}")
        choice=${M[key_all]}
        PO_SERVER_SELECTED_INDEXES=("${!PO_SERVER_IDS[@]}") ;;
      "${M[key_favorites]} "*)
        if po_server_parse_command_selection "${choice:2}"; then
          for i in "${PO_SERVER_SELECTED_INDEXES[@]}"; do
            key=${PO_SERVER_IDS[i]}
            if [[ -n ${PO_FAVORITES[$key]:-} ]]; then unset 'PO_FAVORITES[$key]'; else PO_FAVORITES[$key]='* '; fi
          done
          choice=$((PO_SERVER_SELECTED_INDEXES[0]+1))
        else po_warn "${M[invalid]}"; fi
        continue ;;
      *) po_server_parse_command_selection "$choice" || { po_warn "${M[invalid]}"; continue; } ;;
    esac
    if [[ -t 1 ]]; then
      po_menu_header "${M[preview]}" "${M[screen_preview]}" '' "${parents[@]}" "$current"
    fi
    po_server_execute_selection "${PO_SERVER_SELECTED_INDEXES[@]}" || { po_warn "${M[invalid]}"; po_pause; }
  done
}
po_server_module_menu_loop() {
  local module=$1 choice i group tags PO_DEP_MODE=menu
  local -a groups=()
  read -r -a groups <<<"${PO_GROUPS[$module]}"
  while true; do
    po_menu_header "${M[$module]}" "${M[why_$module]}" '' "${M[server]}"
    if (( !PO_HEADER_ROWS && PO_WIDTH >= 64 && PO_HEIGHT >= 18 )); then po_menu_hint "${M[why_$module]}"; fi
    for i in "${!groups[@]}"; do
      tags=''
      if [[ $module == containers ]] && ! po_tools_available "${groups[i]}"; then tags=unavailable; fi
      po_menu_row "$((i+1))" "${M[${module}_${groups[i]}]}" "$tags"
    done
    po_menu_row "$((${#groups[@]}+1))" "${M[browse_all]}"
    po_menu_back
    po_choice choice || return 0
    [[ $choice != 0 ]] || return 0
    if [[ ! $choice =~ ^[1-9]$ ]] || (( choice > ${#groups[@]}+1 )); then po_warn "${M[invalid]}"; continue; fi
    if (( choice > ${#groups[@]} )); then
      po_server_collect_module "$module"
      group=all
    else
      if [[ $module == containers ]] && ! po_require_tools "${groups[choice-1]}"; then po_pause; continue; fi
      po_server_collect_group "$module" "${groups[choice-1]}"
      group=${module}_${groups[choice-1]}
    fi
    po_server_command_selection_loop "$module" "$group"
  done
}
po_server_filter_menu() {
  local privilege effect
  po_menu_header "${M[filters]}" "${M[screen_filters]}" '' "${M[server]}"
  po_menu_hint "user = ${M[user]}   sudo = ${M[need_root]}"
  po_menu_hint "read = ${M[tag_read]}   change = ${M[tag_change]}   all = ${M[all]}"
  po_field privilege "${M[privilege]} (user/sudo/all)" "$PO_SERVER_PRIVILEGE_FILTER" || return 0
  po_field effect "${M[effect]} (read/change/all)" "$PO_SERVER_EFFECT_FILTER" || return 0
  [[ $privilege =~ ^(user|sudo|all)$ && $effect =~ ^(read|change|all)$ ]] || { po_warn "${M[invalid]}"; return 0; }
  PO_SERVER_PRIVILEGE_FILTER=$privilege
  PO_SERVER_EFFECT_FILTER=$effect
}
po_server_catalog_preview() {
  local PO_SERVER_EXECUTE=0 PO_SERVER_PRIVILEGE_FILTER=all PO_SERVER_EFFECT_FILTER=all
  if [[ -t 1 ]]; then po_menu_header "${M[print_catalog]}" "${M[screen_print_catalog]}" '' "${M[server]}"; fi
  po_server_run_module all
}
po_server_menu_loop() {
  local choice i page offset=0 filters
  while true; do
    po_menu_header "${M[server]}" "${M[screen_server]}"
    if (( PO_HEADER_ROWS && PO_HEIGHT-PO_HEADER_ROWS < 19 || PO_HEIGHT < 22 )); then page=7; else page=13; fi
    po_menu_resume "$page" 13
    for ((i=offset; i<${#PO_MODULES[@]} && i<offset+page; i++)); do
      case "${PO_MODULES[i]}" in
        incident) po_menu_heading investigation ;;
        network) po_menu_heading infrastructure ;;
        users) po_menu_heading applications ;;
      esac
      po_menu_row "$((i+1))" "${M[${PO_MODULES[i]}]}"
    done
    if (( offset+page >= 13 )); then
      po_menu_heading catalog
      po_menu_row 12 "${M[browse_all]}"
      filters=${M[filters]}
      if [[ $PO_SERVER_PRIVILEGE_FILTER != all || $PO_SERVER_EFFECT_FILTER != all ]]; then
        filters+="  (${M[$PO_SERVER_PRIVILEGE_FILTER]} $PO_DOT ${M[tag_$PO_SERVER_EFFECT_FILTER]})"
      fi
      po_menu_row 13 "$filters"
    fi
    if (( page < 13 )); then po_menu_keys previous next; fi
    po_menu_keys search favorites print_catalog back
    po_choice choice || return 0
    if po_menu_turn "$page" 13; then continue; fi
    case "${choice^^}" in
      0) return 0 ;;
      "${M[key_print_catalog]}") po_server_catalog_preview; po_pause ;;
      13) po_server_filter_menu ;;
      12|/|"${M[key_favorites]}")
        if [[ $choice == / ]]; then
          if [[ -t 1 ]]; then po_menu_header "${M[search]}" "${M[screen_find_input]}" '' "${M[server]}"; fi
          po_field PO_SEARCH "${M[search]}" || continue
        fi
        if [[ ${choice^^} == "${M[key_favorites]}" ]]; then PO_FAVORITES_ONLY=1; fi
        po_server_collect_module all
        po_server_command_selection_loop
        PO_SEARCH='' PO_FAVORITES_ONLY=0 ;;
      [1-9]|10|11) po_server_module_menu_loop "${PO_MODULES[choice-1]}" ;;
      *) po_warn "${M[invalid]}" ;;
    esac
  done
}
po_server_print_usage() {
  printf '%s\n  %s [--menu | --module NAME | --all] [--search TEXT] [--run] [--strict] [--no-confirms]\n' "${M[usage]}" "$0"
  printf '  --no-confirms  %s\n' "${M[no_confirms]}"
  printf '  [--privilege user|sudo|all] [--effect read|change|all] [--lang CODE] [--overview]\n  %s\n%s\n' "${PO_MODULES[*]}" "${M[list_only]}"
}
po_server_show_intro() {
  po_section "PenguinOps $PO_ARROW ${M[server]}"
  if (( !PO_SERVER_EXECUTE )); then po_info "${M[list_only]}"; fi
  po_warn_unsupported_distro
}
main() {
  local module='' menu=0 overview=0
  while (( $# )); do
    case "$1" in
      --menu) menu=1 ;;
      --overview) overview=1 ;;
      --lang|--module|--search|--privilege|--effect)
        po_require_value "$@" || return 2
        case "$1" in
          --lang) po_language "$2" || return 2 ;;
          --module) module=$2 ;;
          --search) PO_SEARCH=$2 ;;
          --privilege) [[ $2 =~ ^(user|sudo|all)$ ]] || { po_fail "${M[invalid]}"; return 1; }; PO_SERVER_PRIVILEGE_FILTER=$2 ;;
          --effect) [[ $2 =~ ^(read|change|all)$ ]] || { po_fail "${M[invalid]}"; return 1; }; PO_SERVER_EFFECT_FILTER=$2; PO_SERVER_EFFECT_FILTER_EXPLICIT=1 ;;
        esac
        shift ;;
      --all) module=all ;;
      --run) PO_SERVER_EXECUTE=1 ;;
      --no-confirms) PO_CONFIRM_FLAG=$1 ;;
      --strict) PO_SERVER_CONTINUE_ON_ERROR=0 ;;
      --help|-h) po_server_print_usage; return 0 ;;
      *) po_server_print_usage; return 1 ;;
    esac
    shift
  done
  if (( overview )); then source "$PROJECT_ROOT/lib/overview.sh"; po_overview; return; fi
  if [[ -n $PO_SEARCH && -z $module ]]; then module=all; fi
  if [[ -n $PO_SEARCH ]] && (( PO_SERVER_EXECUTE )); then po_fail "${M[list_only]}"; return 2; fi
  if (( PO_SERVER_EXECUTE && !PO_SERVER_EFFECT_FILTER_EXPLICIT )); then PO_SERVER_EFFECT_FILTER='read'; fi
  if (( menu )) && [[ -n $module ]]; then
    po_server_collect_module "$module" || return 1
    po_server_command_selection_loop "$module"
  elif [[ -z $module ]]; then po_server_menu_loop
  else po_server_show_intro; po_server_run_module "$module"; fi
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
