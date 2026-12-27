#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() { printf '%s / %s\n  %s --target-dir VALUE --output-dir VALUE [--max-size VALUE] [--exclude VALUE]\n' "${M[usage]}" "${M[home]}" "$0"; }
target_dir=''
output_dir=''
max_size=''
exclude=()
while (( $# )); do
  case "$1" in
    --target-dir) po_require_value "$@"; target_dir=$2; shift ;;
    --output-dir) po_require_value "$@"; output_dir=$2; shift ;;
    --max-size) po_require_value "$@"; max_size=$2; shift ;;
    --exclude) po_require_value "$@"; exclude+=("$2"); shift ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
[[ -n $target_dir && -n $output_dir ]] || { show_help; exit 2; }
po_require_tools "${PO_ACTION_TOOLS[home]}" || exit 1
po_section "${M[backup]} $PO_ARROW ${M[home]}"
target_dir=$(realpath -e -- "$target_dir")
output_dir=$(realpath -e -- "$output_dir")
[[ -d $target_dir && $target_dir != "$output_dir" && $target_dir != / ]] || { po_fail "${M[invalid]}"; exit 1; }
po_info "${M[source]} $PO_DOT $target_dir"
args=(-C "$target_dir" --no-recursion --exclude=.cache --exclude=".cache/*" --exclude=__pycache__ --exclude="__pycache__/*")
po_info "${M[exclude]} $PO_DOT .cache, __pycache__"
for pattern in "${exclude[@]}"; do
  po_info "${M[exclude]} $PO_DOT $pattern"
  args+=("--exclude=$pattern" "--exclude=$pattern/*")
done
skip=()
if [[ $output_dir == "$target_dir/"* ]]; then
  rel="./${output_dir#"$target_dir"/}"
  po_info "${M[exclude]} $PO_DOT $rel"
  skip+=(-samefile "$output_dir" -prune -o)
fi
if [[ -n $max_size ]]; then
  [[ $max_size =~ ^[+]?[1-9][0-9]*[bcwkMG]?$ ]] || { po_fail "${M[invalid]} $PO_DOT $max_size"; exit 2; }
  po_info "${M[size]} $PO_DOT $max_size"
  skip+=(-type f -size "+${max_size#+}" -o)
fi
backup_list=$(mktemp)
(cd "$target_dir" && find . "${skip[@]}" -print0) >"$backup_list"
backup_archive "$output_dir" backup_homedir "$target_dir" "${args[@]}" --null --files-from="$backup_list"
