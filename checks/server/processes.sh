#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_processes_tree() {
  po_server_section processes_tree
  po_server_cmd processes_01 "ps -eo pid,ppid,user,stat,etime,cmd --forest" 'ps'
  po_server_cmd processes_02 "pstree -pa" 'pstree'
  po_server_cmd processes_03 "ps aux | awk '\$8 ~ /Z/ {print}'" 'ps awk'
  po_server_cmd processes_04 "ps aux | awk '\$8 ~ /D/ {print}'" 'ps awk'
  po_server_cmd processes_05 "sudo lsof -nP | awk '{print \$1, \$2}' | sort | uniq -c | sort -nr | head -n 30" 'lsof awk sort uniq head'
  po_server_cmd processes_06 "sudo ss -tulpn" 'ss'
}

run_server_processes_limits() {
  po_server_section processes_limits
  po_server_cmd processes_07 "systemctl show --property DefaultLimitNOFILE --property DefaultLimitNPROC" 'systemctl'
  po_server_cmd processes_08 "ps -eo user= | sort | uniq -c | sort -nr" 'ps sort uniq'
  po_server_cmd processes_09 "ps -eo pid,user,etime,cmd --sort=etime | tail -n 30" 'ps tail'
  po_server_cmd processes_10 "systemctl list-units --type=service --state=running --no-pager | awk '{print \$1}' | xargs -r systemctl show -p MemoryCurrent -p Id --value 2>/dev/null" 'systemctl awk xargs'
}

run_server_processes_suite() {
  run_server_processes_tree
  run_server_processes_limits
}
