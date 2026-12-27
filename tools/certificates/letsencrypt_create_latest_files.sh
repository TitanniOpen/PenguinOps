#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
dir='' yes=0
while (( $# )); do
  case $1 in
    -h|--help) printf '%s  %s --certs-dir DIR [--yes]\n' "${M[usage]}" "$0"; exit ;;
    --certs-dir=*) dir=${1#*=} ;;
    --certs-dir) po_require_value "$@"; dir=$2; shift ;;
    -y|--yes) yes=1 ;;
    *) po_fail "${M[arguments]} ($1)"; exit 2 ;;
  esac
  shift
done
[[ -d $dir && -w $dir ]] || { po_fail "${M[invalid]} (--certs-dir)"; exit 2; }
po_require_tools "${PO_ACTION_TOOLS[latest]}" || exit 1
source "$PO_LIB/certificates.sh"
cd -- "$dir"
types=(cert chain fullchain privkey)
latest=0
for file in cert[0-9]*.pem; do
  [[ $file =~ ^cert([1-9][0-9]{0,8})\.pem$ ]] || continue
  n=${BASH_REMATCH[1]}
  (( n > latest )) || continue
  for type in "${types[@]}"; do
    [[ -s $type$n.pem && -f $type$n.pem && ! -L $type$n.pem ]] || continue 2
  done
  latest=$n
done
(( latest )) || { po_fail "${M[incomplete]} $PO_DOT $PWD"; exit 1; }
po_cert_pair "cert$latest.pem" "privkey$latest.pem"
cmp -s <(cat "cert$latest.pem" "chain$latest.pem") "fullchain$latest.pem" || { po_fail "${M[incomplete]}"; exit 1; }
changes=()
po_section "${M[latest]} $PO_DOT $PWD"
for type in "${types[@]}"; do
  src="$type$latest.pem" dest="${type}_last.pem"
  [[ ! -L $dest && ( ! -e $dest || -f $dest ) ]] || { po_fail "${M[exists]} $PO_DOT $dest"; exit 1; }
  if cmp -s "$src" "$dest"; then
    [[ $type == privkey ]] || continue
    mode=$(stat -c %a -- "$dest")
    (( 8#$mode & 077 )) || continue
  fi
  printf '  %s -> %s' "$src" "$dest"
  if [[ $type == privkey ]]; then printf ' (0600)'; fi
  printf '\n'
  changes+=("$type")
done
(( ${#changes[@]} )) || { po_ok "${M[unchanged]}"; exit; }
(( yes )) || po_confirm_action "${M[latest]}"
work=$(mktemp -d .penguinops.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
for type in "${changes[@]}"; do
  mode=644
  [[ $type != privkey ]] || mode=600
  install -m "$mode" "$type$latest.pem" "$work/$type"
done
for type in "${changes[@]}"; do mv -fT "$work/$type" "${type}_last.pem"; done
po_ok "${M[done]}"
