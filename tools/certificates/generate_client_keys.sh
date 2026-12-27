#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$PO_LIB/menu.sh"

valid_ca() {
  openssl x509 -in "$1" -noout -ext basicConstraints 2>/dev/null | grep -q 'CA:TRUE'
}

choose_file() {
  local file
  local -a items=()
  while IFS= read -r -d '' file; do
    if [[ $1 == ca ]]; then
      valid_ca "$file" || continue
    else
      openssl pkey -noout -passin pass: -in "$file" &>/dev/null || continue
    fi
    items+=("$file")
  done < <(find "$search" -type f \( -name "*.$2" -o -name '*.pem' \) -print0 | sort -z)
  (( ${#items[@]} )) || { po_fail "${M[not_found]} ($2)"; exit 1; }
  if [[ ${PO_MENU_CHILD:-} != 1 || ! -t 1 ]]; then po_section "$3"; fi
  po_pick_item "$1" items "$3" "$4" '' "${M[nav_certificates]}" "${M[client]}" || exit $?
  [[ -n ${!1} ]] || exit 1
}

ca='' signer='' search='' name='' days='' output_dir=.
while (( $# )); do
  case $1 in
    -h|--help) printf '%s  %s (--ca-cert-file CRT --ca-key-file KEY | --ca-searchpath DIR) [--client-name CN] [--days N] [--output-dir DIR]\n' "${M[usage]}" "$0"; exit ;;
    --ca-cert-file) po_require_value "$@"; ca=$2 ;;
    --ca-key-file) po_require_value "$@"; signer=$2 ;;
    --ca-searchpath) po_require_value "$@"; search=$2 ;;
    --client-name) po_require_value "$@"; name=$2 ;;
    --days) po_require_value "$@"; days=$2 ;;
    --output-dir) po_require_value "$@"; output_dir=$2 ;;
    *) po_fail "${M[arguments]} ($1)"; exit 2 ;;
  esac
  shift 2
done
po_require_tools "${PO_ACTION_TOOLS[client]}" "${search:+find sort realpath}" || exit 1
source "$PO_LIB/certificates.sh"
po_section "${M[client]}"
if [[ -n $search ]]; then
  search=$(realpath -e -- "$search")
  [[ -n $ca ]] || choose_file ca crt "CA $PO_DOT ${M[certificate]}" "${M[screen_pick_cert]}"
  [[ -n $signer ]] || choose_file signer key "CA $PO_DOT ${M[private]}" "${M[screen_pick_key]}"
fi
[[ -f $ca && -f $signer ]] && valid_ca "$ca" || { po_fail "${M[invalid]} (CA)"; exit 2; }
po_cert_pair "$ca" "$signer"
po_cert_fields
mkdir -p -- "$output_dir"
for ext in key csr crt; do
  file="$output_dir/$name.$ext"
  [[ ! -e $file && ! -L $file ]] || { po_fail "${M[exists]} $PO_DOT $file"; exit 1; }
done
work=$(mktemp -d -- "$output_dir/.penguinops.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:secp384r1 -out "$work/key"
chmod 400 -- "$work/key"
openssl req -new -utf8 -key "$work/key" -out "$work/csr" -subj "/CN=$name"
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'extendedKeyUsage=clientAuth' >"$work/extensions"
openssl x509 -req -in "$work/csr" -CA "$ca" -CAkey "$signer" -set_serial "0x$(openssl rand -hex 16)" \
  -out "$work/crt" -days "$days" -extfile "$work/extensions"
openssl verify -partial_chain -purpose sslclient -CAfile "$ca" "$work/crt"
for ext in key csr crt; do ln -T -- "$work/$ext" "$output_dir/$name.$ext"; done
po_ok "${M[certificate]} $PO_DOT $output_dir/$name.crt"
po_info "${M[private]} $PO_DOT $output_dir/$name.key"
po_info "CSR $PO_DOT $output_dir/$name.csr"
