#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() { printf '%s / %s\n  %s --docker-volumes-dir VALUE --output-dir VALUE [--ignore-volume VALUE] [--include-metadata]\n' "${M[usage]}" "${M[volumes]}" "$0"; }
docker_volumes_dir=''
output_dir=''
ignore_volume=()
include_metadata=0
while (( $# )); do
  case "$1" in
    --docker-volumes-dir) po_require_value "$@"; docker_volumes_dir=$2; shift ;;
    --output-dir) po_require_value "$@"; output_dir=$2; shift ;;
    --ignore-volume) po_require_value "$@"; ignore_volume+=("$2"); shift ;;
    --include-metadata) include_metadata=1 ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
[[ -n $docker_volumes_dir && -n $output_dir ]] || { show_help; exit 2; }
po_section "${M[backup]} $PO_ARROW ${M[volumes]}"
po_is_root || { po_fail "${M[need_root]}"; exit 1; }
tools=("${PO_ACTION_TOOLS[volumes]}")
if (( include_metadata )); then tools+=(cmp); fi
po_require_tools "${tools[@]}" || exit 1
docker_volumes_dir=$(realpath -e -- "$docker_volumes_dir")
output_dir=$(realpath -e -- "$output_dir")
[[ -d $docker_volumes_dir && $output_dir/ != "${docker_volumes_dir%/}/"* ]] || { po_fail "${M[invalid]}"; exit 1; }

for path in "$docker_volumes_dir"/*; do
  [[ -d $path && ! -L $path ]] || continue
  volume=${path##*/}
  for ignored in "${ignore_volume[@]}"; do
    if [[ $volume == "$ignored" ]]; then po_info "${M[skip]} $PO_DOT $volume"; continue 2; fi
  done
  if po_command_exists docker; then
    kind=$(docker volume inspect -f '{{.Options.type}}' "$volume" 2>/dev/null || :)
    if [[ $kind =~ ^(nfs|cifs|smb|sshfs|fuse) ]]; then po_warn "${M[skip]} $PO_DOT $volume ($kind)"; continue; fi
  fi
  po_info "${M[inc]} $PO_DOT $volume"
  backup_archive "$output_dir" "$volume" "$path" -C "$path" .
done
if (( include_metadata )); then
  meta="$docker_volumes_dir/metadata.db"
  if [[ -f $meta && ! -L $meta ]]; then
    backup_output "$output_dir" metadata.db
    cat -- "$meta" >"${backup_temp:?}"
    cmp -- "$meta" "$backup_temp"
    backup_publish
  else po_warn "${M[skip]} $PO_DOT $meta"; fi
fi
