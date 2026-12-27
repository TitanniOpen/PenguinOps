#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_storage_mounts() {
  po_server_section storage_mounts
  po_server_cmd storage_01 "df -hT" 'df'
  po_server_cmd storage_02 "df -ih" 'df'
  po_server_cmd storage_03 "lsblk -f" 'lsblk'
  po_server_cmd storage_04 "findmnt" 'findmnt'
  po_server_cmd storage_05 "mount | sort" 'mount sort'
  po_server_cmd storage_06 "grep -vE '^[[:space:]]*(#|$)' /etc/fstab" 'grep'
  po_server_cmd storage_07 "swapon --show" 'swapon'
}

run_server_storage_usage() {
  po_server_section storage_usage
  po_server_cmd storage_08 "sudo du -xhd1 / 2>/dev/null | sort -h" 'du sort'
  po_server_cmd storage_09 "sudo du -xhd1 /var 2>/dev/null | sort -h" 'du sort'
  po_server_cmd storage_10 "sudo find / -xdev -type f -size +500M -printf '%s %p\n' 2>/dev/null | sort -nr | head -n 40" 'find sort head'
  po_server_cmd storage_11 "sudo lsof +L1" 'lsof'
  po_server_cmd storage_12 "journalctl --disk-usage" 'journalctl'
  po_server_cmd storage_13 "sudo du -hxd1 /var/log 2>/dev/null | sort -h" 'du sort'
}

run_server_storage_large_scan() {
  po_server_section storage_large
  po_storage_commands / 2 30 500M n
  po_server_cmd storage_14 "$PO_DU" 'du sort head'
  po_server_cmd storage_15 "$PO_FIND" 'find sort head numfmt'
}

po_storage_commands() {
  local scan_root="$1" depth="$2" limit="$3" min_size="$4" include_mounts="$5" quoted_root
  [[ "$scan_root" == /* && -d "$scan_root" && "$min_size" =~ ^[1-9][0-9]*[ckMG]?$ ]] &&
    po_validate_positive_integer "$depth" && po_validate_positive_integer "$limit" || return 1

  printf -v quoted_root '%q' "${scan_root}"
  if [[ "${include_mounts}" == "s" ]]; then
    PO_DU="sudo du -hd${depth} --exclude=/proc --exclude=/sys --exclude=/dev --exclude=/run ${quoted_root} 2>/dev/null | sort -hr | head -n ${limit}"
    PO_FIND="sudo find ${quoted_root} \\( -path /proc -o -path /sys -o -path /dev -o -path /run \\) -prune -o -type f -size +${min_size} -printf '%s %p\\n' 2>/dev/null | sort -nr | head -n ${limit} | numfmt --field=1 --to=iec"
  else
    PO_DU="sudo du -xhd${depth} ${quoted_root} 2>/dev/null | sort -hr | head -n ${limit}"
    PO_FIND="sudo find ${quoted_root} -xdev -type f -size +${min_size} -printf '%s %p\\n' 2>/dev/null | sort -nr | head -n ${limit} | numfmt --field=1 --to=iec"
  fi

}

run_server_storage_health() {
  po_server_section storage_health
  po_server_cmd storage_16 "sudo journalctl -k --since '7 days ago' --no-pager | grep -Ei 'error|fail|i/o|nvme|sata|scsi|ext4|xfs|btrfs'" 'journalctl grep'
  po_server_cmd storage_17 "sudo smartctl -H /dev/sda" 'smartctl'
  po_server_cmd storage_18 "sudo smartctl -H /dev/nvme0" 'smartctl'
  po_server_cmd storage_19 "cat /proc/mdstat" 'cat'
  po_server_cmd storage_20 "sudo pvs; sudo vgs; sudo lvs" 'pvs vgs lvs'
  po_server_cmd storage_21 "sudo zpool status" 'zpool'
}

run_server_storage_suite() {
  run_server_storage_mounts
  run_server_storage_usage
  run_server_storage_large_scan
  run_server_storage_health
}
