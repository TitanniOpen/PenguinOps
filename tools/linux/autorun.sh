#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Keep all installer state out of the user's shell.
po_load_autorun() {
  local dir script subdir pyenv_bin user='' install=false
  local PO_AUTORUN_USER PO_AUTORUN_HOME=${HOME:-} PO_AUTORUN_SCRIPTS_ROOT='' PO_AUTORUN_ALLOW_INSTALL=false
  dir=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || return 1
  local modules="$dir/autorun.d"
  while (( $# )); do
    case $1 in
      --user|--home-dir|--autorun-dir|--scripts-root)
        [[ -n ${2:-} && $2 != --* ]] || { printf '%s <value>\n' "$1" >&2; return 2; }
        case $1 in
          --user) user=$2 ;;
          --home-dir) PO_AUTORUN_HOME=$2 ;;
          --autorun-dir) modules=$2 ;;
          --scripts-root) PO_AUTORUN_SCRIPTS_ROOT=$2 ;;
        esac
        shift ;;
      --allow-install) PO_AUTORUN_ALLOW_INSTALL=true ;;
      --install-bashrc) install=true ;;
      --help|-h) printf 'source %q [--user USER] [--home-dir DIR] [--autorun-dir DIR] [--scripts-root DIR] [--install-bashrc] [--allow-install]\n' "$dir/autorun.sh"; return 0 ;;
      *) printf '%s (--help)\n' "$1" >&2; return 2 ;;
    esac
    shift
  done
  if [[ -n $user || -n $PO_AUTORUN_SCRIPTS_ROOT ]]; then
    (source "$dir/../../lib/common.sh"; po_require_tools "${user:+getent}" "${PO_AUTORUN_SCRIPTS_ROOT:+find sort realpath}") || return 1
  fi
  if [[ -n $user ]]; then
    [[ $user =~ ^[a-z_][a-z0-9_-]*[$]?$ ]] || return 2
    PO_AUTORUN_HOME=$(getent passwd "$user" | cut -d: -f6)
  fi
  PO_AUTORUN_USER=${user:-$(id -un)}
  if [[ ! -d $PO_AUTORUN_HOME || ! -d $modules || ${BASH_SOURCE[0]} == "$0" ]]; then
    (source "$dir/../../lib/common.sh"; po_fail "${M[need_source]} $PO_DOT ${M[home]} $PO_AUTORUN_HOME $PO_DOT $modules")
    return 1
  fi
  if [[ $install == true ]]; then
    (
      source "$dir/../../lib/common.sh"
      source "$PO_LIB/shell.sh"
      target="$PO_AUTORUN_HOME/.bashrc"
      printf -v autorun_call 'source %q --home-dir %q --autorun-dir %q' "$dir/autorun.sh" "$PO_AUTORUN_HOME" "$(realpath -e -- "$modules")"
      if [[ -n $PO_AUTORUN_SCRIPTS_ROOT ]]; then printf -v autorun_call '%s --scripts-root %q' "$autorun_call" "$PO_AUTORUN_SCRIPTS_ROOT"; fi
      po_append_autorun() {
        if [[ -f $target ]]; then cat -- "$target" || return 1; fi
        printf '\n# PenguinOps\n%s\n' "$autorun_call"
      }
      if [[ ! -L $target && -f $target ]] && grep -Fxq -- "$autorun_call" "$target"; then
        po_info "${M[unchanged]} $PO_DOT $target"
      else po_shell_write "$target" po_append_autorun false; fi
    ) || return 1
  fi
  for script in "$modules"/*.sh; do
    [[ -f $script ]] || continue
    # shellcheck source=/dev/null
    source "$script" || return 1
  done
}
if po_load_autorun "$@"; then
  unset -f po_load_autorun
else
  unset -f po_load_autorun
  return 1 2>/dev/null || exit 1
fi
