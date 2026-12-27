#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
umask 077

po_cert_fields() {
  [[ -n $name ]] || po_field name "${M[name]}" || exit 1
  [[ -n $days ]] || po_field days "${M[days]}" 365 || exit 1
  if [[ ! $name =~ ^[[:alnum:]][[:alnum:]_.@[:blank:]-]{0,63}$ || $name == *[[:cntrl:]]* ]] ||
       ! po_validate_positive_integer "$days"; then
    po_fail "${M[invalid]} (${M[name]} / ${M[days]})"; exit 2
  fi
}

po_cert_pair() {
  local cert key
  cert=$(openssl x509 -in "$1" -pubkey -noout) || return 1
  key=$(openssl pkey -in "$2" -pubout) || return 1
  [[ $cert == "$key" ]] || { po_fail "${M[pair]}"; return 1; }
}
