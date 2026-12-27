#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() { printf '%s / %s\n  %s --sourcefolder VALUE --outputfolder VALUE --filename VALUE [--consider-files VALUE]\n' "${M[usage]}" "${M[folder]}" "$0"; }
sourcefolder=''
outputfolder=''
filename=''
consider_files=''
while (( $# )); do
  case "$1" in
    --sourcefolder) po_require_value "$@"; sourcefolder=$2; shift ;;
    --outputfolder) po_require_value "$@"; outputfolder=$2; shift ;;
    --filename) po_require_value "$@"; filename=$2; shift ;;
    --consider-files) po_require_value "$@"; consider_files=$2; shift ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
[[ -n $sourcefolder && -n $outputfolder && -n $filename ]] || { show_help; exit 2; }
po_require_tools "${PO_ACTION_TOOLS[folder]}" "${consider_files:+find}" || exit 1
po_section "${M[backup]} $PO_ARROW ${M[folder]}"
sourcefolder=$(realpath -e -- "$sourcefolder")
outputfolder=$(realpath -e -- "$outputfolder")
if [[ ! -d $sourcefolder || $outputfolder/ == "${sourcefolder%/}/"* ]] || ! po_validate_filename "$filename"; then
  po_fail "${M[invalid]} $PO_DOT $sourcefolder / $outputfolder"; exit 1
fi
po_info "${M[source]} $PO_DOT $sourcefolder"
if [[ -n $consider_files ]]; then
  po_info "${M[pattern]} $PO_DOT $consider_files"
  backup_list=$(mktemp)
  find "$sourcefolder" -type f -name "$consider_files" -printf '%P\0' >"$backup_list"
  backup_archive "$outputfolder" "$filename" "$sourcefolder" -C "$sourcefolder" --null --files-from="$backup_list"
else
  backup_archive "$outputfolder" "$filename" "$sourcefolder" -C "$sourcefolder" .
fi
