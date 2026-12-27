#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"
source "$SCRIPT_DIR/../../lib/backup.sh"

show_help() {
  printf '%s / %s\n  %s [--user VALUE] [--home-dir VALUE] [--backup-root VALUE] [--etc-items VALUE] [--home-max-size VALUE] [--docker-volumes-dir VALUE] [--ignore-volume VALUE] [--no-include-metadata] [--skip-etc] [--skip-home] [--skip-docker] [--dry-run-clean | --clean [--unattended]] [--no-confirms]\n' "${M[usage]}" "${M[routine]}" "$0"
  printf '  --no-confirms  %s\n' "${M[no_confirms]}"
}
user=''
home_dir=''
backup_root=''
etc_items=''
home_max_size=''
docker_volumes_dir='/var/lib/docker/volumes'
ignore_volume=()
no_include_metadata=0
skip_etc=0
skip_home=0
skip_docker=0
dry_run_clean=0
clean=0
unattended=0
while (( $# )); do
  case "$1" in
    --user) po_require_value "$@"; user=$2; shift ;;
    --home-dir) po_require_value "$@"; home_dir=$2; shift ;;
    --backup-root) po_require_value "$@"; backup_root=$2; shift ;;
    --etc-items) po_require_value "$@"; etc_items=$2; shift ;;
    --home-max-size) po_require_value "$@"; home_max_size=$2; shift ;;
    --docker-volumes-dir) po_require_value "$@"; docker_volumes_dir=$2; shift ;;
    --ignore-volume) po_require_value "$@"; ignore_volume+=("$2"); shift ;;
    --no-include-metadata) no_include_metadata=1 ;;
    --skip-etc) skip_etc=1 ;;
    --skip-home) skip_home=1 ;;
    --skip-docker) skip_docker=1 ;;
    --dry-run-clean) dry_run_clean=1 ;;
    --clean) clean=1 ;;
    --no-confirms) PO_CONFIRM_FLAG=$1 ;;
    --unattended) unattended=1 ;;
    --help|-h) show_help; exit 0 ;;
    *) show_help; exit 2 ;;
  esac
  shift
done
po_section "${M[backup]} $PO_ARROW ${M[routine]}"
if (( clean && dry_run_clean || unattended && !clean )); then show_help; exit 2; fi
if (( skip_etc && skip_home && skip_docker && !clean && !dry_run_clean )); then po_warn "${M[skipped_job]}"; exit 0; fi
user=${user:-$(po_original_user)}
po_validate_username "$user" || { po_fail "${M[invalid]} $PO_DOT $user"; exit 2; }
if (( !skip_etc || !skip_docker )); then po_is_root || { po_fail "${M[need_root]}"; exit 1; }; fi
tools=()
if [[ -z $home_dir ]]; then tools+=(getent); fi
if (( !skip_etc )); then tools+=("${PO_ACTION_TOOLS[etc]}"); fi
if (( !skip_home )); then tools+=("${PO_ACTION_TOOLS[home]}"); fi
if (( !skip_docker )); then
  tools+=("${PO_ACTION_TOOLS[volumes]}")
  if (( !no_include_metadata )); then tools+=(cmp); fi
fi
if (( clean || dry_run_clean )); then tools+=("${PO_ACTION_TOOLS[cleanup]}"); fi
po_require_tools "${tools[@]}" || exit 1
if [[ -z $home_dir ]]; then home_dir=$(getent passwd "$user" | cut -d: -f6) || home_dir=''; fi
[[ -d $home_dir && $home_dir != / ]] || { po_fail "${M[home]} $PO_DOT $user"; exit 1; }
backup_root=${backup_root:-"$home_dir/Backups"}
po_info "${M[user]} $PO_DOT $user   ${M[home]} $PO_DOT $home_dir"
po_info "${M[target]} $PO_DOT $backup_root"
if (( !skip_etc )); then
  if [[ -z $etc_items ]]; then
    etc_items=ssh,letsencrypt,docker
    case $(po_family) in deb) etc_items+=,apt,network ;; rpm) etc_items+=,dnf,NetworkManager,firewalld ;; esac
  fi
  bash "$SCRIPT_DIR/backup_configs_folder.sh" --backup-dir "$backup_root/Server_etc" --items "$etc_items"
fi
if (( !skip_home )); then
  mkdir -p -- "$backup_root/User_home"
  args=(--target-dir "$home_dir" --output-dir "$backup_root/User_home")
  if [[ -n $home_max_size ]]; then args+=(--max-size "$home_max_size"); fi
  if [[ $(realpath -m -- "$backup_root") == "$(realpath -e -- "$home_dir")/"* ]]; then
    # Only the automatic exclusion is a literal path. User exclusions are tar patterns.
    relative=$(realpath --relative-to="$home_dir" -- "$backup_root")
    relative=${relative//\\/\\\\}
    relative=${relative//\*/\\*}
    relative=${relative//\?/\\?}
    args+=(--exclude "./${relative//\[/\\[}")
  fi
  bash "$SCRIPT_DIR/backup_home_folder.sh" "${args[@]}"
fi
if (( !skip_docker )); then
  mkdir -p -- "$backup_root/Docker/Volumes"
  args=(--docker-volumes-dir "$docker_volumes_dir" --output-dir "$backup_root/Docker/Volumes")
  if (( !no_include_metadata )); then args+=(--include-metadata); fi
  for volume in "${ignore_volume[@]}"; do args+=(--ignore-volume "$volume"); done
  bash "$SCRIPT_DIR/backup_docker_allvolumes.sh" "${args[@]}"
fi
if (( dry_run_clean || clean )); then
  args=(--backups-folder "$backup_root" --months-retention 6 --weeks-retention 3 --days-retention 6)
  if (( clean )); then args+=(--apply); fi
  if (( unattended )); then args+=(--unattended); fi
  [[ -z $PO_CONFIRM_FLAG ]] || args+=("$PO_CONFIRM_FLAG")
  bash "$SCRIPT_DIR/backup_clean.sh" "${args[@]}"
fi
