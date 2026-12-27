#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/lib/common.sh"

po_toolkit_self_check_body() {
  local file group mode tool feature reason total=0 warnings=0 failures=0
  local -a tools
  local -a required=(bin/po-menu.sh bin/po-server.sh checks/{security,server,selfcheck}.sh
    lib/{common,dependencies,keyboard,menu,actions,security,overview,backup,shell,certificates}.sh tools/security/{admin,transaction}.sh
    tools/docker/upgrade_container_image.sh tools/ssh/generate_ssh_keys.sh
    tools/backup/backup_{clean,configs_folder,docker_allvolumes,docker_volume,generico,home_folder,routine}.sh
    tools/certificates/{certbot_check_services,certbot_install,certbot_renew_certificates,generate_ca,generate_client_keys,letsencrypt_create_latest_files}.sh
    tools/linux/{autorun,generate_bashrc,generate_bash_aliases}.sh
    tools/linux/autorun.d/{00.check_defaults,02.add_paths,03.bash_preferences,09.pyenv_initialize}.sh
    checks/security/{docker,fail2ban,firewall,onboarding,packages,sshd,sudo,updates}.sh
    checks/server/{incident,logs,services,network,storage,resources,processes,users,containers,web,databases}.sh)
  for file in "${PO_LANGUAGES[@]}"; do required+=("locales/$file.tsv"); done
  if [[ ${PO_MENU_CHILD:-} != 1 ]]; then
    po_section "${M[selfcheck]} $PO_ARROW $(po_detect_distro) $PO_DOT Bash $BASH_VERSION"
  fi
  for file in "${required[@]}"; do
    total=$((total+1))
    file="$PROJECT_ROOT/$file"
    reason=''
    if [[ ! -f $file || ! -r $file ]]; then
      po_note_summary FAIL PenguinOps "${M[self_read]} $PO_DOT $file"; failures=$((failures+1)); continue
    fi
    mode=$(stat -c %a -- "$file") || mode=0
    if (( 8#$mode & 022 )); then reason="${M[self_permissions]} ($mode)"
    elif [[ $file == "$PROJECT_ROOT/bin/"* && ! -x $file ]]; then reason="${M[self_exec]}"
    elif grep -q $'\r' "$file"; then reason=CRLF
    fi
    if [[ -n $reason ]]; then
      po_note_summary WARN PenguinOps "$reason $PO_DOT $file"; warnings=$((warnings+1))
    elif [[ ${PO_VERBOSE:-0} == 1 ]]; then po_ok "$file"; fi
  done
  if [[ :$PATH: != *":$PROJECT_ROOT/bin:"* && ! $(type -P penguinops) -ef "$PROJECT_ROOT/penguinops" ]]; then
    po_note_summary WARN PATH "${M[self_path]} $PO_DOT $PROJECT_ROOT/bin"; warnings=$((warnings+1))
  fi
  for group in "docker ${PO_ACTION_TOOLS[upgrade]} compose" 'podman podman' 'certificates openssl certbot cmp' 'ssh ssh-keygen' \
    'security systemctl systemd-run visudo timeout' 'backup tar gzip find stat realpath'; do
    feature=${group%% *}
    po_missing_tools tools "${group#* }"
    for tool in "${tools[@]}"; do
      po_note_summary WARN "${M[$feature]}" "${M[missing]} $PO_DOT $tool"; warnings=$((warnings+1))
    done
  done
  if [[ -t 1 ]]; then
    po_result_count "$total" "${M[self_checks]}"
    po_result_count "$warnings" WARN "$PO_COLOR_WARN"
    po_result_count "$failures" FAIL "$PO_COLOR_FAIL"
  else
    po_info "${M[self_checks]}  $total $PO_DOT WARN $warnings $PO_DOT FAIL $failures"
  fi
  if (( !warnings && !failures )); then po_note_summary OK PenguinOps "${M[self_files]}"; fi
  (( failures == 0 ))
}
run_toolkit_self_check() {
  local result=0
  po_reset_summary
  po_toolkit_self_check_body || result=$?
  po_print_summary
  return "$result"
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  while (( $# )); do
    case "$1" in
      --lang) po_require_value "$@"; po_language "$2"; shift ;;
      --verbose) PO_VERBOSE=1 ;;
      --help|-h) printf '%s  %s [--lang CODE] [--verbose]\n' "${M[usage]}" "$0"; exit 0 ;;
      *) po_fail "${M[arguments]} $1"; exit 2 ;;
    esac
    shift
  done
  run_toolkit_self_check
fi
