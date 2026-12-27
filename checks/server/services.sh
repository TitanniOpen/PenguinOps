#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_services_systemd() {
  po_server_section services_systemd
  po_server_cmd services_01 "systemctl --failed --no-pager" 'systemctl'
  po_server_cmd services_02 "systemctl list-units --type=service --state=running --no-pager" 'systemctl'
  po_server_cmd services_03 "systemctl list-unit-files --type=service --state=enabled --no-pager" 'systemctl'
  po_server_cmd services_04 "systemctl list-timers --all --no-pager" 'systemctl'
  po_server_cmd services_05 "systemctl list-sockets --all --no-pager" 'systemctl'
  po_server_cmd services_06 "systemctl list-jobs --no-pager" 'systemctl'
  po_server_cmd services_07 "systemd-analyze blame | head -n 40" 'systemd-analyze head'
  po_server_cmd services_08 "systemd-analyze critical-chain" 'systemd-analyze'
}

run_server_services_common() {
  po_server_section services_common
  po_server_cmd services_09 "systemctl status ssh sshd --no-pager" 'systemctl'
  po_server_cmd services_10 "systemctl status fail2ban --no-pager" 'systemctl'
  po_server_cmd services_11 "systemctl status ufw --no-pager" 'systemctl'
  po_server_cmd services_12 "systemctl status docker containerd --no-pager" 'systemctl'
  po_server_cmd services_13 "systemctl status nginx --no-pager" 'systemctl'
  po_server_cmd services_14 "systemctl status apache2 httpd --no-pager" 'systemctl'
  po_server_cmd services_15 "systemctl status postgresql --no-pager" 'systemctl'
  po_server_cmd services_16 "systemctl status mysql mariadb --no-pager" 'systemctl'
  po_server_cmd services_17 "systemctl status redis redis-server --no-pager" 'systemctl'
  po_server_cmd services_18 "systemctl status cron crond --no-pager" 'systemctl'
}

run_server_services_details() {
  po_server_section services_details
  po_server_cmd services_19 "systemctl show ssh sshd -p ActiveState -p SubState -p NRestarts -p ExecMainStatus" 'systemctl'
  po_server_cmd services_20 "systemctl show nginx -p ActiveState -p SubState -p NRestarts -p ExecMainStatus" 'systemctl'
  po_server_cmd services_21 "systemctl list-dependencies --reverse network-online.target --no-pager" 'systemctl'
}

run_server_services_suite() {
  run_server_services_systemd
  run_server_services_common
  run_server_services_details
}
