#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run in a subshell so that a sourced autorun keeps the caller's traps and umask.
po_shell_write() (
  set -euo pipefail
  local target=$1 render=$2 yes=$3 tmp backup before=none
  umask 077
  po_require_tools "${PO_ACTION_TOOLS[shell_write]}" || exit 1
  if [[ -L $target || ( -e $target && ! -f $target ) ]]; then po_fail "${M[exists]} $PO_DOT $target"; exit 1; fi
  tmp=$(mktemp -- "$target.XXXXXXXX") || exit 1
  trap 'rm -f -- "$tmp"' EXIT
  if [[ -f $target ]]; then before=$(sha256sum -- "$target") || exit 1; fi
  "$render" >"$tmp" || exit 1
  bash -n -- "$tmp" || exit 1
  if cmp -s -- "$target" "$tmp"; then po_info "${M[unchanged]} $PO_DOT $target"; exit 0; fi
  if [[ $yes != true ]]; then
    # Show the new content without copying secrets from an existing profile to the terminal.
    po_section "${M[preview]} $PO_DOT $target"
    if [[ $render == po_append_autorun ]]; then printf '%s\n' "${autorun_call:?}"; else cat -- "$tmp"; fi
    if [[ -f $target ]]; then po_info "${M[backup_verify]}"; fi
    po_confirm_action "${M[generate]} $PO_DOT $target" || exit 1
  fi
  if [[ $before == none ]]; then
    ln -T -- "$tmp" "$target" || exit 1
  else
    if [[ -L $target || $(sha256sum -- "$target") != "$before" ]]; then po_fail "${M[modified]}"; exit 1; fi
    backup=$(mktemp -- "$target.XXXXXXXX.bak") || exit 1
    cp -- "$target" "$backup" || exit 1
    po_info "${M[backup]} $PO_DOT $backup"
    mv -fT -- "$tmp" "$target" || exit 1
  fi
  po_ok "${M[done]} $PO_DOT $target"
)

po_generate_shell() {
  local file=$1 output='' home_dir=${HOME:-} user='' scripts_root='' local_bin=true yes=false install=false
  shift
  while (( $# )); do
    case $1 in
      -h|--help) printf '%s  %s [--output-file FILE | --install] [--home-dir DIR] [--user USER] [--yes]\n' "${M[usage]}" "$0"
        if [[ $file == bashrc ]]; then printf '  [--scripts-root DIR] [--no-local-bin]\n'; fi
        return 0 ;;
      --output-file) po_require_value "$@"; output=$2; shift ;;
      --home-dir) po_require_value "$@"; home_dir=$2; shift ;;
      --user) po_require_value "$@"; user=$2; shift ;;
      --scripts-root|--no-local-bin)
        [[ $file == bashrc ]] || { po_fail "${M[arguments]} ($1)"; return 2; }
        if [[ $1 == --no-local-bin ]]; then local_bin=false
        else po_require_value "$@"; scripts_root=$2; shift; fi ;;
      --yes|-y) yes=true ;;
      --install) install=true ;;
      *) po_fail "${M[arguments]} ($1)"; return 2 ;;
    esac
    shift
  done
  if [[ -n $user ]]; then
    po_validate_username "$user" || return 2
    po_require_tools getent || return 1
    home_dir=$(getent passwd "$user" | cut -d: -f6) || { po_fail "${M[not_found]} $PO_DOT $user"; return 1; }
  fi
  if [[ $install == true ]]; then
    [[ -d $home_dir && -z $output ]] || { po_fail "${M[invalid]}"; return 2; }
    output="$home_dir/.$file"
  fi
  if [[ -n $output ]]; then po_shell_write "$output" render_profile "$yes"; else render_profile; fi
}
