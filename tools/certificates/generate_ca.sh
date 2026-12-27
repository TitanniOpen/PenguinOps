#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
name='' days='' algorithm='' output_dir=.
while (( $# )); do
  case $1 in
    -h|--help) printf '%s  %s [--name CN] [--days N] [--algorithm rsa|ed25519] [--output-dir DIR]\n' "${M[usage]}" "$0"; exit ;;
    --name) po_require_value "$@"; name=$2 ;;
    --days) po_require_value "$@"; days=$2 ;;
    --algorithm) po_require_value "$@"; algorithm=$2 ;;
    --output-dir) po_require_value "$@"; output_dir=$2 ;;
    *) po_fail "${M[arguments]} ($1)"; exit 2 ;;
  esac
  shift 2
done
po_require_tools "${PO_ACTION_TOOLS[ca]}" || exit 1
source "$PO_LIB/certificates.sh"
po_section "${M[ca]}"
po_cert_fields
[[ -n $algorithm ]] || po_field algorithm "${M[algorithm]} (1 RSA / 2 Ed25519)" ed25519
case ${algorithm,,} in
  1|rsa) options=(-algorithm RSA -pkeyopt rsa_keygen_bits:4096) ;;
  2|ed25519) options=(-algorithm ED25519) ;;
  *) po_fail "${M[invalid]}"; exit 2 ;;
esac
dir="$output_dir/$name"
key="$dir/private/$name.key"
cert="$dir/$name.crt"
mkdir -p -- "$output_dir"
mkdir -- "$dir" || { po_fail "${M[exists]} $PO_DOT $dir"; exit 1; }
mkdir -- "$dir"/{certs,crl,newcerts,private}
touch -- "$dir"/{certs,crl,newcerts}/index "$dir/crl/crl.pem"
openssl rand -out "$dir/private/serial" -hex 16
printf '1000\n' >"$dir/private/crlnumber"
openssl genpkey "${options[@]}" -out "$key"
chmod 400 -- "$key"
openssl req -key "$key" -new -x509 -out "$cert" -days "$days" \
  -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign' \
  -utf8 -subj "/CN=$name"
openssl verify -CAfile "$cert" "$cert"
po_ok "${M[certificate]} $PO_DOT $cert"
po_info "${M[private]} $PO_DOT $key"
