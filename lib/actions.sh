#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The first listing owns an action. Additional listings are shortcuts to it.
PO_AREAS=(server security backup containers certificates linux)
declare -A PO_ITEMS=() PO_OWNER=() PO_GROUP=()
po_group() {
  local area=$1 group=$2 id
  shift 2
  for id in "$@"; do
    PO_ITEMS[$area]+=" $id"
    PO_GROUP[$area/$id]=$group
    PO_OWNER[$id]=${PO_OWNER[$id]:-$area}
  done
}
po_group quick nav_quick overview selfcheck
po_group server catalog browse inspect_docker inspect_podman
po_group certificates certbot_group status renew install latest
po_group certificates issuance ca client
po_group certificates access_keys ssh
po_group security preparation review onboarding summary
po_group security remote_access admin sudo sshd ssh
po_group security protection firewall fail2ban docker
po_group security maintenance packages updates
po_group backup files folder home etc
po_group backup volumes single_volume volumes
po_group backup retention_group cleanup routine
po_group containers diagnostics inspect_docker inspect_podman docker
po_group containers docker_updates simulate one upgrade
po_group containers backup single_volume volumes
po_group linux autorun autorun
po_group linux shell_files bashrc bash_aliases

declare -A PO_TAGS=(
  [overview]=read [selfcheck]=read [inspect_docker]=read [inspect_podman]=read
  [review]=guided [onboarding]=guided [admin]=guided [sshd]=guided
  [firewall]=guided [fail2ban]=guided [docker]=read [packages]=read [updates]=guided
  [etc]=sudo [single_volume]=sudo [volumes]=sudo [cleanup]=delete [routine]=guided
  [status]=read [renew]=simulate [install]='sudo change' [latest]=change
  [simulate]=simulate [one]=change [upgrade]=change [autorun]=read
)
declare -A PO_TERMS=(
  [review]='audit hardening' [admin]='ssh authorized_keys' [sshd]='OpenSSH sshd_config'
  [sudo]='sudoers wheel visudo' [firewall]='ufw firewalld' [updates]='apt dnf upgrade'
  [folder]='tar gzip' [home]='home' [cleanup]='retention' [routine]='backup'
  [status]='certbot systemd' [renew]='certbot renew' [install]='certbot'
  [latest]='certbot letsencrypt pem' [ca]='openssl CA' [client]='openssl TLS'
  [ssh]='ssh-keygen ed25519 rsa' [bashrc]='.bashrc' [bash_aliases]='.bash_aliases'
  [autorun]='autorun' [browse]='server' [overview]='CPU'
)

po_action_row() {
  local area=$1 id=$2 number=$3 title=${M[nav_$2]:-${M[$2]:-}} tags=${PO_TAGS[$2]:-}
  if [[ $area != "${PO_OWNER[$id]}" ]]; then tags+=" link"; fi
  if ! po_tools_available "${PO_ACTION_TOOLS[$id]:-}" ||
     { [[ $id == firewall ]] && ! po_command_exists ss && ! po_firewall_available; }; then tags+=" unavailable"; fi
  if [[ ${4:-} == search ]]; then
    po_menu_row "$number" "${M[nav_$area]} $PO_ARROW $title" "$tags"
  else po_menu_row "$number" "$title" "$tags" "${M[hint_$id]:-}"; fi
}

po_submenu() {
  local area=$1 choice id group last i page count offset=0
  local -a items
  read -r -a items <<<"${PO_ITEMS[$area]}"
  count=${#items[@]}
  while [[ $area != security || $PO_SEC_EOF == 0 ]]; do
    po_menu_header "${M[nav_$area]}" "${M[screen_$area]}"
    page=$count
    if (( PO_HEADER_ROWS )); then
      po_menu_group_page "$count"
    elif (( PO_HEIGHT < count+7 || (PO_WIDTH < 64 && PO_HEIGHT < count*2+4) )); then
      page=$(( (PO_HEIGHT-6) / (PO_WIDTH < 64 ? 2 : 1) ))
      if (( page < 1 )); then page=1; fi
    fi
    po_menu_resume "$page" "$count"
    last=''
    for ((i=offset; i<count && i<offset+page; i++)); do
      id=${items[i]}
      group=${PO_GROUP[$area/$id]}
      if [[ $group != "$last" ]]; then po_menu_heading "$group" "$count"; last=$group; fi
      po_action_row "$area" "$id" "$((i+1))"
    done
    if (( page < count )); then po_menu_keys previous next back
    else po_menu_back; fi
    po_choice choice || return 0
    if po_menu_turn "$page" "$count"; then continue; fi
    [[ $choice != 0 ]] || return 0
    if [[ $choice =~ ^[1-9][0-9]?$ ]] && (( choice <= ${#items[@]} )); then
      po_open "${items[choice-1]}"
    else po_warn "${M[invalid]}"; fi
  done
}

po_open() {
  local id=$1 area=${PO_OWNER[$1]} PO_DEP_MODE=menu
  if [[ $area != security ]] && ! po_require_tools "${PO_ACTION_TOOLS[$id]:-}"; then
    po_pause
    return 0
  fi
  case "$id" in
    overview)
      if [[ -t 1 ]]; then po_menu_header "${M[overview]}" "${M[screen_overview]}"; fi
      po_overview menu ;;
    selfcheck)
      if [[ -t 1 ]]; then
        po_menu_header "${M[selfcheck]}" "${M[screen_selfcheck]}" "$PO_DOT $(po_detect_distro) $PO_DOT Bash $BASH_VERSION"
      fi
      po_child checks/selfcheck.sh ;;
    browse) po_child checks/server.sh --menu; return ;;
    inspect_docker|inspect_podman)
      po_child checks/server.sh --menu --module containers --search "containers_${id#inspect_}"; return ;;
    *)
      if [[ $area == security ]]; then
        po_security_open "$id" || po_warn "${M[check_fail]}"
        return 0
      fi
      po_menu_header "${M[nav_$id]:-${M[$id]}}" "${M[screen_$id]:-${M[hint_$id]}}" '' "${M[nav_$area]}"
      po_form "$id"; return ;;
  esac
  po_pause
}

po_child() {
  local start=$SECONDS rc=0 preview PO_MENU_CHILD='' PO_MENU_NOTICE=''
  local -a launch=()
  case "$1" in
    checks/selfcheck.sh) if [[ -t 1 ]]; then export PO_MENU_CHILD=1; fi ;;
    checks/server.sh|tools/backup/backup_clean.sh|tools/backup/backup_routine.sh)
      [[ -z $PO_CONFIRM_FLAG ]] || set -- "$@" "$PO_CONFIRM_FLAG" ;;
    tools/docker/upgrade_container_image.sh|tools/certificates/generate_client_keys.sh)
      if [[ -t 0 && -t 1 ]]; then export PO_MENU_CHILD=1 PO_MENU_NOTICE="$PO_CONFIRM_FLAG"; fi ;;
  esac
  if [[ ${elevate:-0} == 1 ]] && ! po_is_root; then
    launch=(sudo -- env "PO_LANG=$PO_LANG")
    if [[ -n ${NO_COLOR:-} ]]; then launch+=(NO_COLOR=1)
    elif [[ -n ${FORCE_COLOR:-} ]]; then launch+=(FORCE_COLOR=1); fi
  fi
  local -a command=("${launch[@]}" bash "$PROJECT_ROOT/$1" "${@:2}")
  if [[ $1 == tools/* ]]; then
    printf -v preview '%q ' "${command[@]}"
    if [[ -t 1 ]]; then
      po_show_planned_command "${M[preview]}" "${preview% }"
      po_rule
    else printf '  %s  %s\n' "${M[preview]}" "$preview"; fi
  fi
  if (( ${#launch[@]} )); then
    po_require_sudo "$1" || { po_warn "${M[denied]}"; return 0; }
  fi
  "${command[@]}" || rc=$?
  # The child picker was cancelled. Resume the parent without another pause.
  if (( rc == 125 )) && [[ $PO_MENU_CHILD == 1 ]]; then return 125; fi
  # The server menu already paused after each selection.
  if [[ $1 == checks/server.sh ]]; then
    if (( rc )); then po_fail "${M[failed]} ($rc)"; po_pause; fi
    return 0
  fi
  # The installation check reports its findings independently of its exit code.
  if [[ -t 1 && ( $1 != checks/selfcheck.sh || $rc != 0 ) ]]; then
    po_run_result "$rc" "$((SECONDS-start))" "${M[failed]} / ${M[cancelled]}"
  else
    if (( rc )); then po_warn "${M[failed]} / ${M[cancelled]} ($rc)"; fi
    po_info "$PO_COLOR_DIM${M[duration]}  $((SECONDS-start))s$PO_COLOR_RESET"
  fi
}

# Each field becomes one argument, including spaces and wildcard patterns.
po_arg() {
  local input
  po_field input "$2" "${3:-}" "${4:-}" || return 1
  if [[ -n $input ]]; then args+=("$1" "$input"); fi
}
po_repeat_arg() {
  local raw item
  local -a items=()
  po_field raw "$2 (${M[items]}, ${M[optional]})" '' optional || return 1
  IFS=, read -r -a items <<<"$raw"
  for item in "${items[@]}"; do [[ -z $item ]] || args+=("$1" "$item"); done
}
po_form() {
  local script='' mode path flag elevate=0 tags
  local -a args=() extra=()
  case "$1" in
    status|renew|install|autorun|bashrc|bash_aliases) ;;
    *) po_menu_hint "${M[form]}" ;;
  esac
  case "$1" in
    folder)
      script=backup/backup_generico
      po_arg --sourcefolder "${M[source]}" || return 0
      po_arg --outputfolder "${M[target]}" || return 0
      po_arg --filename "${M[name]}" backup || return 0
      po_arg --consider-files "${M[pattern]} (${M[optional]})" '' optional || return 0
      if [[ ${args[-2]} == --consider-files ]]; then extra+=(find); fi ;;
    home)
      script=backup/backup_home_folder
      po_arg --target-dir "${M[home]}" "$HOME" || return 0
      po_arg --output-dir "${M[target]}" || return 0
      po_arg --max-size "${M[size]} (+5M, ${M[optional]})" '' optional || return 0
      po_repeat_arg --exclude "${M[exclude]}" || return 0 ;;
    etc)
      elevate=1
      script=backup/backup_configs_folder
      po_arg --backup-dir "${M[target]}" || return 0
      local defaults=ssh,letsencrypt,docker
      case $(po_family) in deb) defaults+=,apt,network ;; rpm) defaults+=,dnf,NetworkManager,firewalld ;; esac
      po_arg --items "/etc $PO_DOT ${M[items]}" "$defaults" || return 0 ;;
    single_volume|volumes)
      elevate=1
      script=backup/backup_docker_allvolumes
      po_arg --docker-volumes-dir "${M[source]}" /var/lib/docker/volumes || return 0
      if [[ $1 == single_volume ]]; then
        script=backup/backup_docker_volume
        po_arg --volume-name "${M[name]}" || return 0
      else
        po_repeat_arg --ignore-volume "${M[exclude]}" || return 0
        if po_ask_yes_no 'metadata.db?'; then args+=(--include-metadata); extra+=(cmp); fi
      fi
      po_arg --output-dir "${M[target]}" || return 0 ;;
    cleanup)
      script=backup/backup_clean
      po_arg --backups-folder "${M[folder]}" || return 0
      po_arg --months-retention "${M[months]}" 6 || return 0
      po_arg --weeks-retention "${M[weeks]}" 3 || return 0
      po_arg --days-retention "${M[days]}" 6 || return 0
      if po_ask_yes_no "${M[apply_clean]}"; then args+=(--apply); fi ;;
    routine)
      script=backup/backup_routine
      po_arg --user "${M[user]}" "$(po_original_user)" || return 0
      po_arg --backup-root "${M[target]} (${M[optional]})" '' optional || return 0
      if po_ask_yes_no '/etc?' y; then elevate=1; extra+=("${PO_ACTION_TOOLS[etc]}"); else args+=(--skip-etc); fi
      if po_ask_yes_no "${M[home]}?" y; then extra+=("${PO_ACTION_TOOLS[home]}"); else args+=(--skip-home); fi
      if po_ask_yes_no "${M[volumes]}?"; then
        elevate=1
        extra+=("${PO_ACTION_TOOLS[volumes]}" cmp)
        po_arg --docker-volumes-dir "${M[source]}" /var/lib/docker/volumes || return 0
        po_repeat_arg --ignore-volume "${M[exclude]}" || return 0
      else args+=(--skip-docker); fi
      if po_ask_yes_no "${M[apply_clean]}"; then args+=(--clean); extra+=("${PO_ACTION_TOOLS[cleanup]}"); fi ;;
    status) script=certificates/certbot_check_services ;;
    renew) script=certificates/certbot_renew_certificates ;;
    install) script=certificates/certbot_install ;;
    latest)
      script=certificates/letsencrypt_create_latest_files
      po_arg --certs-dir "${M[source]}" || return 0 ;;
    ca|client|ssh)
      case "$1" in
        ca) script=certificates/generate_ca; flag=--algorithm ;;
        ssh) script=ssh/generate_ssh_keys; flag=--type ;;
        client)
          script=certificates/generate_client_keys
          po_field path "CA (.crt / ${M[folder]})" || return 0
          if [[ -d $path ]]; then args+=(--ca-searchpath "$path"); extra+=(find sort realpath)
          else args+=(--ca-cert-file "$path"); po_arg --ca-key-file 'CA (.key)' || return 0; fi ;;
      esac
      if [[ $1 == client ]]; then po_arg --client-name "${M[name]}" || return 0
      else
        po_arg --name "${M[name]}" || return 0
        po_arg "$flag" "${M[algorithm]} (ed25519/rsa)" ed25519 || return 0
      fi
      if [[ $1 == ssh ]]; then po_arg --comment "${M[comment]}" "$(id -un)@${HOSTNAME:-localhost}" || return 0
      else po_arg --days "${M[days]}" 365 || return 0; fi
      po_arg --output-dir "${M[target]}" "$PWD" || return 0 ;;
    autorun)
      printf '%s  source %q\n  source %q --install-bashrc%s\n' \
        "$PO_COLOR_BOLD" "$PROJECT_ROOT/tools/linux/autorun.sh" "$PROJECT_ROOT/tools/linux/autorun.sh" "$PO_COLOR_RESET"
      po_pause
      return 0 ;;
    bashrc|bash_aliases)
      script="linux/generate_$1"
      tags=change
      if ! po_tools_available "${PO_ACTION_TOOLS[shell_write]}"; then tags+=' unavailable'; fi
      po_menu_row 1 "${M[view_file]}" read
      po_menu_row 2 "${M[save_file]}" "$tags"
      po_menu_row 3 "${M[install]}  ~/.$1" "$tags"
      po_menu_back
      po_choice mode || return 0
      if [[ $mode == 2 || $mode == 3 ]] && ! po_require_tools "${PO_ACTION_TOOLS[shell_write]}"; then po_pause; return 0; fi
      case "$mode" in
        1) ;; 2) po_arg --output-file "${M[target]}" || return 0 ;; 3) args+=(--install) ;;
        0) return 0 ;; *) po_warn "${M[invalid]}"; return 0 ;;
      esac ;;
    one|upgrade|simulate)
      script=docker/upgrade_container_image
      if [[ $1 == one ]]; then
        po_repeat_arg --container-name "${M[name]}" || return 0
      else
        args+=(--all)
        po_repeat_arg --exclude "${M[exclude]}" || return 0
      fi
      if [[ $1 == simulate ]]; then args+=(--dry-run); fi ;;
    *) po_warn "${M[invalid]}"; return 0 ;;
  esac
  if ! po_require_tools "${extra[@]}"; then po_pause; return 0; fi
  po_child "tools/$script.sh" "${args[@]}" || return 0
  po_pause
}
