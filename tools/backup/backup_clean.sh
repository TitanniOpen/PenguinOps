#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

show_help() {
  printf '%s / %s\n%s --backups-folder DIR --months-retention M --weeks-retention W --days-retention D [--dry-run | --apply [--unattended]] [--no-confirms]\n' "${M[usage]}" "${M[cleanup]}" "$0"
  printf '  --no-confirms  %s\n' "${M[no_confirms]}"
}
apply=0 unattended=0 dry=0 backup_dir='' months='' weeks='' days=''
while (( $# )); do
  case "$1" in
    --backups-folder|--months-retention|--weeks-retention|--days-retention)
      po_require_value "$@"
      case "$1" in
        --backups-folder) backup_dir=$2 ;;
        --months-retention) months=$2 ;;
        --weeks-retention) weeks=$2 ;;
        --days-retention) days=$2 ;;
      esac
      shift ;;
    --apply) apply=1 ;;
    --no-confirms) PO_CONFIRM_FLAG=$1 ;;
    --unattended) unattended=1 ;;
    --dry-run) dry=1 ;;
    -h|--help) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
if [[ ! -d $backup_dir || -L $backup_dir ]] || (( apply && dry || unattended && !apply )); then show_help; exit 2; fi
for duration in "$months" "$weeks" "$days"; do
  [[ $duration =~ ^[1-9][0-9]{0,4}$ ]] || { po_fail "${M[invalid]}"; exit 2; }
done
po_require_tools "${PO_ACTION_TOOLS[cleanup]}" || exit 1
backup_dir=$(realpath -e -- "$backup_dir")
[[ $backup_dir != / ]] || { po_fail "${M[invalid]}"; exit 2; }
declare -A cutoff=()
today=$(date -u +%F)
# Anchor on the first to prevent date from rolling short months into the next one.
last=$(date -u -d "${today%-*}-01 +1 month -$months months -1 day" +%F)
cutoff[M]="${last%-*}-${today##*-}"
if [[ ${cutoff[M]} > $last ]]; then cutoff[M]=$last; fi
cutoff[W]=$(date -u -d "$today $weeks weeks ago" +%F)
cutoff[D]=$(date -u -d "$today $days days ago" +%F)
declare -a files=() identities=()
po_section "${M[cleanup]} $PO_ARROW ${M[preview]}"
# Pre-migration archives have no ownership marker. Leave them for manual review.
pattern='^([0-9]{4}-[0-9]{2}-[0-9]{2})T([0-9]{2})-([0-9]{2})-([0-9]{2})Z_([MWD])_penguinops_([^./-][^/]*\.tar\.gz|metadata\.db)$'
list=$(mktemp)
trap 'rm -f -- "$list"' EXIT
find "$backup_dir" -xdev -type f -name '*_penguinops_*' -links 1 -print0 >"$list"
while IFS= read -r -d '' file; do
  [[ ${file##*/} =~ $pattern && $file != *[[:cntrl:]]* ]] || continue
  day=${BASH_REMATCH[1]} kind=${BASH_REMATCH[5]}
  [[ $day < ${cutoff[$kind]} ]] || continue
  date -u -d "$day ${BASH_REMATCH[2]}:${BASH_REMATCH[3]}:${BASH_REMATCH[4]}" >/dev/null 2>&1 || continue
  files+=("$file")
  identities+=("$(stat -c '%d:%i:%s:%z:%h' -- "$file")")
  printf '  %q\n' "$file"
done <"$list"
po_info "${M[cleanup]} $PO_DOT ${#files[@]}"
if (( !apply )); then po_info "${M[dry]}"; exit 0; fi
(( ${#files[@]} )) || exit 0
if (( !unattended )); then
  po_confirm_critical_action "${M[delete]}" || { po_info "${M[cancelled]}"; exit 1; }
fi
for i in "${!files[@]}"; do
  file=${files[i]}
  if [[ -L $file || ! -f $file || $(realpath -e -- "$file") != "$file" || $(stat -c '%d:%i:%s:%z:%h' -- "$file") != "${identities[i]}" ]]; then
    po_fail "${M[modified]} $file"; exit 1
  fi
  rm -- "$file"
  po_ok "$file"
done
