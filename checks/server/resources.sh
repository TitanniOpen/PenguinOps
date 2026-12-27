#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_resources_capacity() {
  po_server_section resources_capacity
  po_server_cmd resources_01 "uptime" 'uptime'
  po_server_cmd resources_02 "free -h" 'free'
  po_server_cmd resources_03 "lscpu" 'lscpu'
  po_server_cmd resources_04 "hostnamectl" 'hostnamectl'
  po_server_cmd resources_05 "cat /proc/sys/fs/file-nr" 'cat'
  po_server_cmd resources_06 "ulimit -a" 'ulimit'
}

run_server_resources_usage() {
  po_server_section resources_usage
  po_server_cmd resources_07 "ps aux --sort=-%cpu | head -n 25" 'ps head'
  po_server_cmd resources_08 "ps aux --sort=-%mem | head -n 25" 'ps head'
  po_server_cmd resources_09 "ps -eo pid,ppid,ni,pri,pcpu,pmem,nlwp,comm --sort=-nlwp | head -n 30" 'ps head'
  po_server_cmd resources_10 "vmstat 1 5" 'vmstat'
  po_server_cmd resources_11 "iostat -xz 1 3" 'iostat'
  po_server_cmd resources_12 "mpstat 1 3" 'mpstat'
  po_server_cmd resources_13 "systemd-cgtop -b -n 1" 'systemd-cgtop'
}

run_server_resources_pressure() {
  po_server_section resources_pressure
  po_server_cmd resources_14 "sudo journalctl -k --since '30 days ago' --no-pager | grep -Ei 'out of memory|oom|killed process'" 'journalctl grep'
  po_server_cmd resources_15 "sudo journalctl -k --since '7 days ago' --no-pager | grep -Ei 'thermal|thrott|temperature'" 'journalctl grep'
  po_server_cmd resources_16 "printf 'CPUs: '; nproc; uptime" 'nproc uptime'
}

run_server_resources_suite() {
  run_server_resources_capacity
  run_server_resources_usage
  run_server_resources_pressure
}
