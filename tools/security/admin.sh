#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

admin_error() { printf '[FAIL] %s\n' "$*" >&2; }
admin_valid_name() { [[ "$1" =~ ^[a-z_][a-z0-9_-]*[$]?$ && "$1" != root ]]; }

admin_validate_key() {
  local file="$1" count type blob
  [[ -f "$file" && ! -L "$file" && $(stat -c %s "$file") -le 16384 ]] || return 1
  count=$(awk 'NF {n++} END {print n+0}' "$file")
  [[ "$count" == 1 ]] || return 1
  read -r type blob _ <"$file" || [[ -n "$type" && -n "$blob" ]] || return 1
  [[ "$type" =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com)$ ]] || return 1
  ssh-keygen -lf "$file" >/dev/null 2>&1
}

admin_home_safe() {
  local directory="$1" uid="$2"
  [[ "$directory" == /* && "$directory" != / && "$directory" != /home && "$directory" != /root &&
     -d "$directory" && ! -L "$directory" && $(readlink -f "$directory") == "$directory" &&
     $(stat -c %u "$directory") == "$uid" ]]
}

admin_install_key() {
  # Runs as the target user: a raced symlink cannot grant writes to root files.
  local directory="$1" uid="$2" gid="$3" key="$4" auth temp fingerprint entry
  admin_home_safe "$directory" "$uid" || { admin_error "${M[exists]}"; return 1; }
  admin_validate_key "$key" || { admin_error "${M[invalid]}"; return 1; }
  fingerprint=$(ssh-keygen -lf "$key" | awk '{print $2}') || return 1
  entry=$(<"$key") || return 1
  auth="$directory/.ssh/authorized_keys"
  [[ ! -L "$directory/.ssh" && ! -L "$auth" ]] || { admin_error "${M[exists]}"; return 1; }
  if [[ -e "$directory/.ssh" ]]; then
    [[ -d "$directory/.ssh" && $(stat -c %u "$directory/.ssh") == "$uid" ]] || return 1
  fi
  if [[ -e "$auth" ]]; then
    [[ -f "$auth" && $(stat -c %u "$auth") == "$uid" && $(stat -c %h "$auth") == 1 ]] || return 1
  fi
  mkdir -p -- "$directory/.ssh" || return 1
  chmod 0700 "$directory/.ssh" || return 1
  temp=$(mktemp "$directory/.ssh/.po-key.XXXXXXXX") || return 1
  if [[ -f "$auth" ]]; then cat "$auth" >"$temp" || { rm -f -- "$temp"; return 1; }; fi
  # OpenSSH ignores comments and recognizes active keys with access restrictions.
  if ! ssh-keygen -lf "$temp" 2>/dev/null |
      awk -v fingerprint="$fingerprint" '$2 == fingerprint {found=1} END {exit !found}'; then
    # Separate from an existing final line without a newline.
    if [[ -s $temp ]]; then entry=$'\n'$entry; fi
    printf '%s\n' "$entry" >>"$temp" || { rm -f -- "$temp"; return 1; }
  fi
  chmod 0600 "$temp"
  chgrp "$gid" "$temp" || { rm -f -- "$temp"; return 1; }
  mv -fT -- "$temp" "$auth"
}

main() {
  local action="${1:-}" user="${2:-}" entry directory uid gid key backup base code parent
  admin_valid_name "$user" || return 2
  if [[ "$action" == user-key ]]; then
    entry=$(getent passwd "$user") || return 1
    IFS=: read -r _ _ uid gid _ directory _ <<<"$entry"
    [[ $EUID == "$uid" && $EUID != 0 ]] || return 1
    key=$(mktemp) || return 1
    chmod 0600 "$key"
    cat >"$key"
    local result=0
    admin_install_key "$directory" "$uid" "$gid" "$key" || result=$?
    rm -f -- "$key"
    return "$result"
  fi
  [[ $EUID == 0 ]] || { admin_error "${M[need_root]}"; return 1; }
  case "$action" in
    create)
      po_require_tools "${PO_ACTION_TOOLS[admin_create]}" || return 1
      if getent passwd "$user" >/dev/null; then admin_error "${M[exists]}"; return 1; fi
      directory=$(LC_ALL=C useradd -D | sed -n 's/^HOME=//p') || return 1
      [[ $directory == /* && -d $directory && $directory != / ]] || { admin_error "${M[invalid]} (HOME)"; return 1; }
      [[ ! -e "$directory/$user" && ! -L "$directory/$user" ]] || { admin_error "${M[exists]}"; return 1; }
      useradd --create-home --home-dir "$directory/$user" --shell /bin/bash "$user" || return 1
      if ! passwd "$user"; then admin_error "${M[admin_pass]}"; return 1; fi;;
    key)
      [[ $# == 3 ]] || return 2
      po_require_tools "${PO_ACTION_TOOLS[admin_key]}" || return 1
      key="$3"
      admin_validate_key "$key" || { admin_error "${M[admin_input]}"; return 1; }
      entry=$(getent passwd "$user") || return 1
      IFS=: read -r _ _ uid gid _ directory _ <<<"$entry"
      [[ "$uid" != 0 ]] && admin_home_safe "$directory" "$uid" || return 1
      [[ ! -L "$directory/.ssh" && ! -L "$directory/.ssh/authorized_keys" ]] || return 1
      base=/var/lib/penguinops/security
      parent="$base"
      while [[ "$parent" != / ]]; do [[ ! -L "$parent" ]] || return 1; parent=$(dirname "$parent"); done
      install -d -m 0700 "$base"
      [[ $(readlink -f "$base") == "$base" && $(stat -c %u "$base") == 0 ]] || return 1
      backup=$(mktemp -d "$base/keys.XXXXXXXX")
      chmod 0700 "$backup"
      if [[ -f "$directory/.ssh/authorized_keys" ]]; then
        cp -a "$directory/.ssh/authorized_keys" "$backup/authorized_keys.before" || return 1
      fi
      if [[ -d "$directory/.ssh" ]]; then stat -c '%u:%g %a' "$directory/.ssh" >"$backup/ssh-directory.before"; fi
      printf 'Backup (authorized_keys): %s\n' "$backup"
      code="$(declare -p M)
$(declare -f admin_error admin_valid_name admin_validate_key admin_home_safe admin_install_key main)"
      code+=$'\nset -euo pipefail\nmain user-key "$1"\n'
      runuser -u "$user" -- /bin/bash -c "$code" -- "$user" <"$key";;
    *) return 2;;
  esac
}
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
  main "$@"
fi
