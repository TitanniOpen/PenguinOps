#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
run_updates_check() {
  local newest age output pm check rc=0
  po_sec_clear_area Atualizacoes
  po_section "${M[updates]} $PO_DOT ${M[cached]}"
  if ! pm=$(po_package_manager); then
    po_sec_result manager 'NAO APLICAVEL' Atualizacoes "${M[missing]} $PO_DOT APT / DNF"; return 0
  fi
  if [[ $pm == apt-get ]]; then
    newest=$(find /var/lib/apt/lists -maxdepth 1 -type f -name '*InRelease' -printf '%T@\n' 2>/dev/null | sort -nr | head -n 1) || newest=""
    if [[ $newest =~ ^[0-9]+([.][0-9]+)?$ ]]; then
      age=$(($(date +%s)-${newest%%.*}))
      if (( age <= 86400 )); then po_sec_result apt-cache ADEQUADO Atualizacoes "${M[apt_cache]} $PO_DOT ≤ 24 h"
      else po_sec_result apt-cache ATENCAO Atualizacoes "${M[apt_cache]} $PO_DOT ${M[stale]}"; fi
    else po_sec_result apt-cache 'NAO VERIFICADO' Atualizacoes "${M[apt_cache]}"; fi
    if output=$(LC_ALL=C apt-get -s upgrade 2>&1); then
      if grep -q '^Inst ' <<<"$output"; then rc=100; fi
    else rc=1; fi
    if po_command_exists apt-config; then
      po_info "${M[auto_updates]}"
      apt-config dump | awk '/^(APT::Periodic|Unattended-Upgrade::(Automatic-Reboot|Allowed-Origins|Origins-Pattern))/ {print}'
    fi
  else
    check='check-update'
    [[ $pm != dnf5 ]] || check='check-upgrade'
    output=$(LC_ALL=C "$pm" -C "$check" 2>&1) || rc=$?
  fi
  printf '%s\n' "$output"
  case $rc in
    0) po_sec_result upgrades ADEQUADO Atualizacoes "${M[no_updates]}" ;;
    100) po_sec_result upgrades ATENCAO Atualizacoes "${M[available]}" ;;
    *) po_sec_result upgrades 'NAO VERIFICADO' Atualizacoes "${M[check_fail]} ($pm, $rc)" ;;
  esac
  if [[ -e /var/run/reboot-required ]]; then po_sec_result reboot ATENCAO Atualizacoes "${M[restart]}"; fi
}
po_updates_apply_guided() {
  local pm result=0
  po_require_tools elevated manager || return 1
  pm=$(po_package_manager) || return 1
  if [[ $pm == apt-get ]]; then po_sec_action index "${M[refresh]}" apt-get update || return 1
  else po_sec_action index "${M[refresh]}" "$pm" makecache --refresh || return 1; fi
  run_updates_check
  po_sec_action upgrade "${M[apply_updates]}" "$pm" upgrade || result=$?
  run_updates_check
  return "$result"
}
