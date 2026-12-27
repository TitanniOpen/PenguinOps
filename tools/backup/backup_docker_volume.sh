#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() { printf '%s / %s\n  %s --docker-volumes-dir VALUE --output-dir VALUE --volume-name VALUE\n' "${M[usage]}" "${M[single_volume]}" "$0"; }
docker_volumes_dir=''
output_dir=''
volume_name=''
while (( $# )); do
  case "$1" in
    --docker-volumes-dir) po_require_value "$@"; docker_volumes_dir=$2; shift ;;
    --output-dir) po_require_value "$@"; output_dir=$2; shift ;;
    --volume-name) po_require_value "$@"; volume_name=$2; shift ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
[[ -n $docker_volumes_dir && -n $output_dir && -n $volume_name ]] || { show_help; exit 2; }
po_section "${M[backup]} $PO_ARROW ${M[single_volume]}"
po_is_root || { po_fail "${M[need_root]}"; exit 1; }
po_require_tools "${PO_ACTION_TOOLS[single_volume]}" || exit 1
docker_volumes_dir=$(realpath -e -- "$docker_volumes_dir")
output_dir=$(realpath -e -- "$output_dir")
[[ -d $docker_volumes_dir && $output_dir/ != "${docker_volumes_dir%/}/"* ]] || { po_fail "${M[invalid]}"; exit 1; }

po_validate_filename "$volume_name" && [[ -d $docker_volumes_dir/$volume_name && ! -L $docker_volumes_dir/$volume_name ]] ||
  { po_fail "${M[invalid]} $PO_DOT $volume_name"; exit 2; }
backup_archive "$output_dir" "$volume_name" "$docker_volumes_dir/$volume_name" -C "$docker_volumes_dir" -- "$volume_name"
