#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_logs_essential() {
  po_server_section logs_essential
  po_server_cmd logs_01 "sudo journalctl -p warning..alert --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_02 "sudo journalctl -b --no-pager -n 200" 'journalctl'
  po_server_cmd logs_03 "sudo journalctl -b -1 --no-pager -n 200" 'journalctl'
  po_server_cmd logs_04 "systemctl --failed --no-pager" 'systemctl'
  po_server_cmd logs_05 "sudo dmesg -T | tail -n 120" 'dmesg tail'
  po_server_cmd logs_06 "sudo journalctl -k -p warning..alert --since '7 days ago' --no-pager" 'journalctl'
  po_server_cmd logs_07 "sudo tail -n 200 /var/log/syslog" 'tail'
  po_server_cmd logs_08 "sudo tail -n 200 /var/log/messages" 'tail'
}

run_server_logs_auth() {
  po_server_section logs_auth
  po_server_cmd logs_09 "sudo journalctl -u ssh -u sshd --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_10 "sudo tail -n 200 /var/log/auth.log" 'tail'
  po_server_cmd logs_11 "sudo tail -n 200 /var/log/secure" 'tail'
  po_server_cmd logs_12 "sudo lastb -a | head -n 50" 'lastb head'
  po_server_cmd logs_13 "sudo journalctl -u fail2ban --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_14 "sudo tail -n 200 /var/log/fail2ban.log" 'tail'
  po_server_cmd logs_15 "sudo fail2ban-client status" 'fail2ban-client'
  po_server_cmd logs_16 "sudo fail2ban-client status sshd" 'fail2ban-client'
}

run_server_logs_apps() {
  po_server_section logs_apps
  po_server_cmd logs_17 "sudo tail -n 200 /var/log/nginx/access.log" 'tail'
  po_server_cmd logs_18 "sudo tail -n 200 /var/log/nginx/error.log" 'tail'
  po_server_cmd logs_19 "sudo tail -n 200 /var/log/apache2/access.log" 'tail'
  po_server_cmd logs_20 "sudo tail -n 200 /var/log/apache2/error.log" 'tail'
  po_server_cmd logs_21 "sudo journalctl -u docker --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_22 "sudo journalctl -u postgresql --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_23 "sudo journalctl -u mysql -u mariadb --since '24 hours ago' --no-pager -n 200" 'journalctl'
  po_server_cmd logs_24 "sudo journalctl -u redis -u redis-server --since '24 hours ago' --no-pager -n 200" 'journalctl'
}

run_server_logs_space() {
  po_server_section logs_space
  po_server_cmd logs_25 "journalctl --disk-usage" 'journalctl'
  po_server_cmd logs_26 "sudo du -hxd2 /var/log 2>/dev/null | sort -h | tail -n 50" 'du sort tail'
  po_server_cmd logs_27 "sudo find /var/log -xdev -type f -printf '%s %p\n' 2>/dev/null | sort -nr | head -n 50 | numfmt --field=1 --to=iec" 'find sort head numfmt'
  po_server_cmd logs_28 "sudo find /var/log -xdev -type f \\( -name '*.gz' -o -name '*.[0-9]' -o -name '*.old' \\) -printf '%s %p\n' 2>/dev/null | sort -nr | head -n 50 | numfmt --field=1 --to=iec" 'find sort head numfmt'
}

run_server_logs_cleanup() {
  local vacuum_time="${PO_LOG_VACUUM_TIME:-14d}"
  local vacuum_size="${PO_LOG_VACUUM_SIZE:-500M}"
  po_server_section logs_cleanup
  [[ $vacuum_time =~ ^[1-9][0-9]*[smhdw]$ ]] || vacuum_time=14d
  [[ $vacuum_size =~ ^[1-9][0-9]*[KMGT]?$ ]] || vacuum_size=500M
  po_server_cmd logs_29 "sudo journalctl --disk-usage && sudo journalctl --vacuum-time=$vacuum_time && sudo journalctl --disk-usage" 'journalctl' why_retention sudo change
  po_server_cmd logs_30 "sudo journalctl --disk-usage && sudo journalctl --vacuum-size=$vacuum_size && sudo journalctl --disk-usage" 'journalctl' why_retention sudo change
  po_server_cmd logs_31 "sudo logrotate --debug /etc/logrotate.conf" 'logrotate' why_simulate
  po_server_cmd logs_32 "sudo du -sh /var/log && sudo logrotate --force /etc/logrotate.conf && sudo du -sh /var/log" 'du logrotate' why_rotate sudo change
}

run_server_logs_suite() {
  run_server_logs_essential
  run_server_logs_auth
  run_server_logs_apps
  run_server_logs_space
  run_server_logs_cleanup
}
