#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${PROJECT_ROOT}/checks/server.sh"

expected=(15 32 21 20 21 16 10 17 14 16 14)
for index in "${!PO_MODULES[@]}"; do
  po_server_collect_module "${PO_MODULES[index]}"
  [[ ${#PO_SERVER_IDS[@]} == "${expected[index]}" ]]
done
(
  count=0
  PO_SERVER_EXECUTE=1
  po_command_exists() { return 0; }
  po_server_run_command_body() { count=$((count+1)); }
  po_server_run_module incident >/dev/null
  [[ $count == 10 ]]
)
po_server_collect_module all
[[ ${#PO_SERVER_IDS[@]} == 196 ]]
[[ ${#PO_SERVER_CMD_TOOLS[@]} == 196 ]]
for i in "${!PO_SERVER_IDS[@]}"; do
  [[ -n ${PO_SERVER_CMD_TOOLS[i]} ]]
  case ${PO_SERVER_IDS[i]} in
    containers_09) [[ ${PO_SERVER_CMD_TOOLS[i]} == docker ]] ;;
    logs_21) [[ ${PO_SERVER_CMD_TOOLS[i]} == 'journalctl elevated' ]] ;;
    incident_13) [[ ${PO_SERVER_CMD_TOOLS[i]} == 'watch ss' ]] ;;
    logs_32) [[ ${PO_SERVER_CMD_TOOLS[i]} == 'du logrotate elevated' ]] ;;
    databases_03) [[ ${PO_SERVER_CMD_TOOLS[i]} == 'runuser psql elevated' ]] ;;
    web_10) [[ ${PO_SERVER_CMD_TOOLS[i]} == 'find openssl elevated' ]] ;;
  esac
done
(
  for i in "${!PO_SERVER_IDS[@]}"; do
    if po_server_log_query "${PO_SERVER_CMD_COMMANDS[i]#sudo }"; then
      [[ ${PO_SERVER_CMD_EFFECTS[i]} == read ]]
      ! po_server_live "${PO_SERVER_IDS[i]}" || exit 1
    fi
  done
  log=$'[warn]  text\t[ERROR] CRITICAL FATAL\nWARNING: test\nno error in error.log WARNINGS\n\033[32mERROR\033[0m'
  NO_COLOR=1 FORCE_COLOR=1 po_init_colors
  [[ $(po_server_highlight_log <<<"$log") == "$log" ]]
  NO_COLOR='' FORCE_COLOR=1 po_init_colors
  shown=$(po_server_highlight_log <<<"$log")
  [[ $shown == *"${PO_COLOR_WARN}warn$PO_COLOR_RESET"* && $shown == *"${PO_COLOR_WARN}WARNING$PO_COLOR_RESET"* ]]
  for level in ERROR CRITICAL FATAL; do [[ $shown == *"$PO_COLOR_FAIL$level$PO_COLOR_RESET"* ]]; done
  [[ $shown == *$'no error in error.log WARNINGS\n\033[32mERROR\033[0m' ]]
  shown=${shown//"$PO_COLOR_WARN"/}
  shown=${shown//"$PO_COLOR_FAIL"/}
  [[ ${shown//"$PO_COLOR_RESET"/} == "${log//"$PO_COLOR_RESET"/}" ]]
)
(
  PO_SERVER_EXECUTE=1
  PO_SERVER_EFFECT_FILTER=change
  po_server_run_command_body() { exit 1; }
  po_server_menu_loop <<<"${M[key_print_catalog]}"$'\n0' >/dev/null
  [[ ${#PO_SERVER_IDS[@]} == 196 && $PO_SERVER_EXECUTE == 1 && $PO_SERVER_EFFECT_FILTER == change ]]
)
po_server_parse_command_selection '1, 2, 1, 196'
[[ ${PO_SERVER_SELECTED_INDEXES[*]} == "0 1 195" ]]
if po_server_parse_command_selection '1;echo'; then exit 1; fi

PO_SERVER_PRIVILEGE_FILTER="sudo"
PO_SERVER_EFFECT_FILTER="change"
po_server_collect_module logs
[[ ${#PO_SERVER_CMD_COMMANDS[@]} -eq 3 ]]
for index in "${!PO_SERVER_CMD_COMMANDS[@]}"; do
  [[ "${PO_SERVER_CMD_PRIVILEGES[index]}" == sudo ]]
  [[ "${PO_SERVER_CMD_EFFECTS[index]}" == change ]]
done
(
  # Record approved requests and stop before any real privileged command.
  approved=()
  po_command_exists() { return 0; }
  po_require_sudo() { approved+=("$1"); return 1; }
  po_server_execute_selection 2 <<<'y'
  [[ ${approved[*]} == "${M[logs_32]}" ]]
  approved=()
  main --module logs --run --effect change <<<$'y\nCONFIRM\ny'
  [[ ${approved[*]} == "${M[logs_30]} ${M[logs_32]}" ]]
  approved=()
  main --module logs --run --effect change --no-confirms <<<'n'
  [[ ${approved[*]} == "${M[logs_29]} ${M[logs_30]}" ]]
) >/dev/null

PO_SERVER_PRIVILEGE_FILTER="user"
PO_SERVER_EFFECT_FILTER="read"
po_server_collect_group logs essential
[[ ${#PO_SERVER_CMD_COMMANDS[@]} -gt 0 ]]
for index in "${!PO_SERVER_CMD_COMMANDS[@]}"; do
  [[ "${PO_SERVER_CMD_PRIVILEGES[index]}" == user ]]
  [[ "${PO_SERVER_CMD_EFFECTS[index]}" == read ]]
done

PO_SERVER_PRIVILEGE_FILTER="all"
PO_SERVER_EFFECT_FILTER="all"
po_server_collect_group storage large
[[ ${#PO_SERVER_CMD_COMMANDS[@]} -eq 2 ]]
[[ "${PO_SERVER_CMD_COMMANDS[0]}" == *'-x'* ]]
[[ "${PO_SERVER_CMD_COMMANDS[1]}" == *'-xdev'* ]]

PO_SERVER_CONTINUE_ON_ERROR=1
po_server_run_command_body "falha simulada" "false" user read >/dev/null
PO_SERVER_CONTINUE_ON_ERROR=0
for command in 'false' 'false | cat' 'false | head -n 1' 'false | yes | head -n 1' 'false; true'; do
  if po_server_run_command_body "strict" "$command" user read >/dev/null; then exit 1; fi
done
po_server_run_command_body "limited output" 'yes | head -n 1' user read >/dev/null
(
  ps() { if [[ $1 == aux ]]; then return 42; fi; }
  pstree() { :; }
  systemctl() { :; }
  export -f ps pstree systemctl
  if shown=$(main --run --strict --module processes --privilege user); then exit 1; fi
  [[ $shown == *'(42)'* && $shown != *"${M[processes_04]}"* ]]
)
(
  po_server_collect_module web
  sites=$(mktemp -d)
  trap 'rm -rf -- "$sites"' EXIT
  touch "$sites/site"
  ln -s site "$sites/enabled"
  command=${PO_SERVER_CMD_COMMANDS[1]//\/etc\/nginx\/sites-enabled/'"$1"'}
  shown=$(bash -c "$command" test "$sites")
  [[ $shown == *"$sites/enabled"* && $shown == *"$sites/site"* ]]
)

captured_effect=""
po_server_show_intro() { :; }
po_server_run_module() { captured_effect="${PO_SERVER_EFFECT_FILTER}"; }
PO_SERVER_EXECUTE=0
PO_SERVER_EFFECT_FILTER="all"
PO_SERVER_EFFECT_FILTER_EXPLICIT=0
main --module logs --run >/dev/null
[[ "${captured_effect}" == read ]]

printf 'test_server_catalog: OK\n'
