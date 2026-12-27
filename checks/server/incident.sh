#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_incident_quick() {
  po_server_section incident_quick
  po_server_cmd incident_01 "hostnamectl; uptime; free -h; df -hT" 'hostnamectl uptime free df'
  po_server_cmd incident_02 "systemctl --failed --no-pager" 'systemctl'
  po_server_cmd incident_03 "sudo journalctl -p err..alert --since '2 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd incident_04 "sudo ss -tulpn" 'ss'
  po_server_cmd incident_05 "ps aux --sort=-%cpu | head -n 20" 'ps head'
  po_server_cmd incident_06 "ps aux --sort=-%mem | head -n 20" 'ps head'
  po_server_cmd incident_07 "df -hT; df -ih" 'df'
  po_server_cmd incident_08 "sudo journalctl -k --since '24 hours ago' --no-pager | grep -Ei 'oom|out of memory|killed process'" 'journalctl grep'
  po_server_cmd incident_09 "last -a | head -n 30" 'last head'
  po_server_cmd incident_10 "sudo journalctl -u ssh -u sshd --since '2 hours ago' --no-pager -n 120" 'journalctl'
}

run_server_incident_follow() {
  po_server_section incident_follow
  po_server_cmd incident_11 "sudo journalctl -f" 'journalctl'
  po_server_cmd incident_12 "sudo journalctl -u SERVICE.service -f" 'journalctl'
  po_server_cmd incident_13 "watch -n 2 'ss -tulpn'" 'watch ss'
  po_server_cmd incident_14 "top" 'top'
  po_server_cmd incident_15 "watch -n 5 'df -hT; echo; df -ih'" 'watch df'
}

run_server_incident_suite() {
  run_server_incident_quick
  run_server_incident_follow
}
