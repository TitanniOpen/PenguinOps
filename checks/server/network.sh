#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_network_ports() {
  po_server_section network_ports
  po_server_cmd network_01 "sudo ss -tulpn" 'ss'
  po_server_cmd network_02 "sudo ss -tlpn" 'ss'
  po_server_cmd network_03 "sudo ss -ulpn" 'ss'
  po_server_cmd network_04 "ss -tunap state established" 'ss'
  po_server_cmd network_05 "ss -s" 'ss'
  po_server_cmd network_06 "ss -Htun state established | awk '{print \$5}' | sed 's/:[^:]*$//' | sort | uniq -c | sort -nr | head -n 30" 'ss awk sed sort uniq head'
  po_server_cmd network_07 "sudo lsof -i -P -n | grep LISTEN" 'lsof grep'
}

run_server_network_local() {
  po_server_section network_local
  po_server_cmd network_08 "ip -brief addr" 'ip'
  po_server_cmd network_09 "ip route show table main" 'ip'
  po_server_cmd network_10 "ip route get 1.1.1.1" 'ip'
  po_server_cmd network_11 "ip neigh show" 'ip'
  po_server_cmd network_12 "resolvectl status" 'resolvectl'
  po_server_cmd network_13 "cat /etc/resolv.conf" 'cat'
  po_server_cmd network_14 "ip -s link" 'ip'
}

run_server_network_firewall() {
  po_server_section network_firewall
  po_server_cmd network_15 "sudo ufw status verbose" 'ufw'
  po_server_cmd network_16 "sudo nft list ruleset" 'nft'
  po_server_cmd network_17 "sudo iptables -S" 'iptables'
  po_server_cmd network_18 "sudo iptables -t nat -S" 'iptables'
  po_server_cmd network_19 "sudo firewall-cmd --list-all" 'firewall-cmd'
  po_server_cmd network_20 "sudo conntrack -S" 'conntrack'
}

run_server_network_suite() {
  run_server_network_ports
  run_server_network_local
  run_server_network_firewall
}
