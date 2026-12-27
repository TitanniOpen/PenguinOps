#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$PROJECT_ROOT/checks/security.sh"
source "$PROJECT_ROOT/lib/overview.sh"

po_hub_keys() {
  po_menu_heading nav_quick
  po_menu_keys overview review selfcheck
  if (( PO_HEIGHT >= 22 )); then po_rule; fi
  po_menu_keys search language help exit
}

po_help() {
  local name=$0 prefix=''
  if [[ ${PO_LAUNCHED:-} == 1 ]]; then
    name=penguinops
    printf -v prefix '%q/' "$PROJECT_ROOT"
  fi
  if [[ ${1:-} == menu ]]; then po_menu_header "${M[help]}" "${M[screen_help]}"
  else po_menu_title "${M[help]}"; fi
  printf '%s\n  %s [--lang CODE] [--no-confirms] [--overview | --search TEXT | --help]\n' "${M[usage]}" "$name"
  printf '  PO_LANG  %s\n' "${PO_LANGUAGES[*]}"
  printf '  --no-confirms  %s\n' "${M[no_confirms]}"
  printf '  bash %sbin/po-server.sh --module logs --privilege user --effect read\n  bash %schecks/security.sh --onboarding\n' "$prefix" "$prefix"
  po_hub_keys
  po_menu_hint "${M[list_only]}"
  po_menu_hint "${M[form]}"
  po_menu_hint "${M[about]}"
  printf '  %s/LICENSE  /  %s/docs/%s.md\n' "$PROJECT_ROOT" "$PROJECT_ROOT" "$PO_LANG"
}

po_languages() {
  local choice i
  local -a names=('English (US)' 'Português (Brasil)' Español Deutsch Français Italiano 简体中文)
  po_menu_header "${M[language]}" "${M[screen_language]}"
  for i in "${!names[@]}"; do po_menu_row "$((i+1))" "${names[i]}  [${PO_LANGUAGES[i]}]"; done
  po_menu_back
  po_choice choice || return 0
  case "$choice" in
    0) return 0 ;;
    [1-7]) po_language "${PO_LANGUAGES[choice-1]}" ;;
    *) po_warn "${M[invalid]}" ;;
  esac
}

po_search() {
  local query=$1 area id text choice i offset=0 end page
  local -a hits=()
  for area in "${PO_AREAS[@]}" quick; do
    for id in ${PO_ITEMS[$area]}; do
      [[ ${PO_OWNER[$id]} == "$area" ]] || continue
      text="$area $id ${M[nav_$area]} ${M[${PO_GROUP[$area/$id]}]} ${M[nav_$id]:-} ${M[$id]:-} ${M[hint_$id]:-} ${PO_TERMS[$id]:-}"
      if [[ ${text,,} == *"${query,,}"* ]]; then hits+=("$id"); fi
    done
  done
  while (( ${#hits[@]} )); do
    po_menu_header "${M[search]}" "${M[screen_search]}" "$PO_ARROW $query"
    page=$(( (PO_HEIGHT-PO_HEADER_ROWS-6) / (PO_WIDTH < 64 ? 3 : 2) ))
    if (( page < 1 )); then page=1; fi
    po_menu_resume "$page" "${#hits[@]}"
    end=$((offset+page))
    for ((i=offset; i<end && i<${#hits[@]}; i++)); do
      id=${hits[i]}
      po_action_row "${PO_OWNER[$id]}" "$id" "$((i+1))" search
    done
    if (( ${#hits[@]} > page )); then po_menu_keys previous next; fi
    po_menu_keys server back
    po_choice choice || return 0
    if po_menu_turn "$page" "${#hits[@]}"; then continue; fi
    case "${choice^^}" in
      0|'') return 0 ;;
      "${M[key_server]}") po_child checks/server.sh --menu --search "$query" ;;
      *)
        if [[ $choice =~ ^[1-9][0-9]?$ ]] && (( choice <= ${#hits[@]} )); then
          po_open "${hits[choice-1]}"
        else po_warn "${M[invalid]}"; continue; fi ;;
    esac
    po_interactive_keys || return 0
  done
  po_child checks/server.sh --menu --search "$query"
}

po_main_menu() {
  local choice query i area
  while true; do
    po_menu_title "${M[app]}"
    po_host
    po_overview compact
    po_menu_heading management
    for i in "${!PO_AREAS[@]}"; do
      area=${PO_AREAS[i]}
      po_menu_row "$((i+1))" "${M[nav_$area]}" '' "${M[hint_$area]}" inline
    done
    po_hub_keys
    po_choice choice || return 0
    case "${choice^^}" in
      0) return 0 ;;
      1) po_open browse ;;
      [2-6]) po_submenu "${PO_AREAS[choice-1]}" ;;
      "${M[key_overview]}") po_open overview ;;
      "${M[key_review]}") po_open review ;;
      "${M[key_selfcheck]}") po_open selfcheck ;;
      '?') po_help menu; po_pause ;;
      "${M[key_language]}") po_languages; choice=${M[key_language]} ;;
      /)
        if [[ -t 1 ]]; then po_menu_header "${M[search]}" "${M[screen_search_input]}"; fi
        if po_field query "${M[search]}"; then po_search "$query"; fi ;;
      *) po_warn "${M[invalid]}" ;;
    esac
  done
}

if [[ ${BASH_SOURCE[0]} != "$0" ]]; then return 0; fi
mode=menu
while (( $# )); do
  case "$1" in
    --lang) po_require_value "$@"; po_language "$2"; shift ;;
    --no-confirms) PO_CONFIRM_FLAG=$1 ;;
    --overview) mode=overview ;;
    --search) po_require_value "$@"; mode=search; query=$2; shift ;;
    --help|-h) mode=help ;;
    *) po_fail "${M[arguments]} $1"; exit 2 ;;
  esac
  shift
done
case $mode in
  menu) po_main_menu ;;
  help) po_help ;;
  overview) po_overview ;;
  search) po_search "$query" ;;
esac
