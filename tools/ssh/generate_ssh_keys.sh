#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
key_type='' name='' comment='' output_dir=.
options=()
while (( $# )); do
  case $1 in
    -h|--help) printf '%s  %s [--type ed25519|rsa] [--name NAME] [--comment TEXT] [--output-dir DIR] [--empty-passphrase]\n' "${M[usage]}" "$0"; exit ;;
    --type) po_require_value "$@"; key_type=$2 ;;
    --name) po_require_value "$@"; name=$2 ;;
    --comment) po_require_value "$@"; comment=$2 ;;
    --output-dir) po_require_value "$@"; output_dir=$2 ;;
    --empty-passphrase) options=(-N ''); shift; continue ;;
    *) po_fail "${M[arguments]} ($1)"; exit 2 ;;
  esac
  shift 2
done
po_require_tools "${PO_ACTION_TOOLS[ssh]}" || exit 1
po_section "${M[ssh]}"
[[ -n $key_type ]] || po_field key_type "${M[algorithm]} (1 Ed25519 / 2 RSA)" ed25519
case ${key_type,,} in
  1|ed25519) options+=(-t ed25519) ;;
  2|rsa) options+=(-t rsa -b 4096) ;;
  *) po_fail "${M[invalid]}"; exit 2 ;;
esac
[[ -n $name ]] || po_field name "${M[name]}"
[[ -n $comment ]] || po_field comment "${M[comment]}" "$(id -un)@${HOSTNAME:-localhost}"
po_validate_filename "$name" && [[ $comment != *[[:cntrl:]]* ]] || { po_fail "${M[invalid]}"; exit 2; }
umask 077
mkdir -p -- "$output_dir"
base="$output_dir/$name.openssh"
for file in "$base.key" "$base.pub" "$base.key.pub"; do
  [[ ! -e $file && ! -L $file ]] || { po_fail "${M[exists]} $PO_DOT $file"; exit 1; }
done
work=$(mktemp -d -- "$output_dir/.penguinops.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
ssh-keygen -q "${options[@]}" -f "$work/key" -C "$comment"
ln -T -- "$work/key" "$base.key"
ln -T -- "$work/key.pub" "$base.pub"
po_ok "${M[private]} $PO_DOT $base.key"
po_info "${M[public]} $PO_DOT $base.pub"
ssh-keygen -lf "$base.pub"
