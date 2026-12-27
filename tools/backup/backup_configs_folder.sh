#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() { printf '%s / %s\n  %s --backup-dir VALUE --items VALUE\n' "${M[usage]}" "${M[etc]}" "$0"; }
backup_dir=''
items=''
while (( $# )); do
  case "$1" in
    --backup-dir) po_require_value "$@"; backup_dir=$2; shift ;;
    --items) po_require_value "$@"; items=$2; shift ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
[[ -n $backup_dir && -n $items ]] || { show_help; exit 2; }
po_section "${M[backup]} $PO_ARROW ${M[etc]}"
po_is_root || { po_fail "${M[need_root]}"; exit 1; }
po_require_tools "${PO_ACTION_TOOLS[etc]}" || exit 1
IFS=, read -r -a selected <<<"$items"
include=()
for item in "${selected[@]}"; do
  [[ $item =~ ^[[:alnum:]_][[:alnum:]_.-]*$ ]] || { po_fail "${M[invalid]} $PO_DOT $item"; exit 2; }
  if [[ -d /etc/$item && ! -L /etc/$item ]]; then
    po_info "${M[inc]} $PO_DOT /etc/$item"; include+=("$item")
  else po_warn "${M[skip]} $PO_DOT /etc/$item"; fi
done
(( ${#include[@]} )) || { po_fail "${M[no_results]}"; exit 1; }
mkdir -p -- "$backup_dir"
backup_archive "$backup_dir" backup_etc /etc -C /etc -- "${include[@]}"
