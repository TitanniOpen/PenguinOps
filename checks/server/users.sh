#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_users_sessions() {
  po_server_section users_sessions
  po_server_cmd users_01 "who -a" 'who'
  po_server_cmd users_02 "w" 'w'
  po_server_cmd users_03 "last -a | head -n 50" 'last head'
  po_server_cmd users_04 "lastlog | head -n 80" 'lastlog head'
  po_server_cmd users_05 "sudo lastb -a | head -n 50" 'lastb head'
}

run_server_users_accounts() {
  po_server_section users_accounts
  po_server_cmd users_06 "awk -F: '\$7 !~ /(nologin|false)$/ {print \$1, \$3, \$6, \$7}' /etc/passwd" 'awk'
  po_server_cmd users_07 "awk -F: '\$3 == 0 {print}' /etc/passwd" 'awk'
  po_server_cmd users_08 "getent group sudo" 'getent'
  po_server_cmd users_09 "getent group wheel" 'getent'
  po_server_cmd users_10 "sudo grep -RhvE '^[[:space:]]*(#|$)' /etc/sudoers /etc/sudoers.d 2>/dev/null" 'grep'
  po_server_cmd users_11 "sudo awk -F: '\$2 ~ /^!|^\\*/ {print \$1}' /etc/shadow" 'awk'
  po_server_cmd users_12 "sudo awk -F: '\$2 == \"\" {print \$1}' /etc/shadow" 'awk'
}

run_server_users_ssh_cron() {
  po_server_section users_ssh_cron
  po_server_cmd users_13 "sudo find /root /home -maxdepth 3 -name authorized_keys -type f -print 2>/dev/null" 'find'
  po_server_cmd users_14 "sudo find /root /home -maxdepth 2 -name .ssh -type d -printf '%m %u:%g %p\n' 2>/dev/null" 'find'
  po_server_cmd users_15 "crontab -l" 'crontab'
  po_server_cmd users_16 "sudo find /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.monthly /etc/cron.weekly -maxdepth 1 -type f -print -exec sed -n '1,120p' {} \\;" 'find sed'
  po_server_cmd users_17 "systemctl list-timers --all --no-pager" 'systemctl'
}

run_server_users_suite() {
  run_server_users_sessions
  run_server_users_accounts
  run_server_users_ssh_cron
}
