#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
umask 077
backup_temp=''
backup_list=''
trap 'if [[ -n $backup_list ]]; then rm -f -- "$backup_list"; fi; if [[ -n $backup_temp ]]; then rm -f -- "$backup_temp"; fi' EXIT

backup_output() {
  local dir=$1 name=$2 stamp kind=D
  po_validate_filename "$name" || { po_fail "${M[invalid]} ($name)"; return 1; }
  [[ -d $dir && -w $dir && ! -L $dir ]] || { po_fail "${M[target]} $PO_DOT $dir"; return 1; }
  stamp=$(date -u +%Y-%m-%dT%H-%M-%SZ)
  if [[ ${stamp:8:2} == 01 ]]; then kind=M
  elif [[ $(date -u +%u) == 7 ]]; then kind=W; fi
  backup_file="$dir/${stamp}_${kind}_penguinops_$name"
  backup_temp=$(mktemp -- "$dir/.penguinops.XXXXXXXX")
  po_info "${M[target]} $PO_DOT $backup_file"
}

backup_publish() {
  # Hard-link creation fails atomically if another writer already published this name.
  ln -T -- "$backup_temp" "$backup_file"
  rm -- "$backup_temp"
  backup_temp=''
  po_ok "${M[done]} $PO_DOT $backup_file"
}

backup_archive() {
  local out=$1 name=$2 origin=$3 estimate free
  shift 3
  estimate=$(du -sh -- "$origin" 2>/dev/null | cut -f1) || estimate='?'
  free=$(df -hP -- "$out" | awk 'NR==2 {print $4}')
  po_info "${M[estimate]}  $estimate   ${M[space]}  $free"
  backup_output "$out" "$name.tar.gz"
  tar -czf "$backup_temp" "$@"
  po_info "${M[verify]}"
  tar -tzf "$backup_temp" >/dev/null
  backup_publish
}
