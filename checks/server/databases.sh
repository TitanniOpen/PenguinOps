#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_databases_postgresql() {
  po_server_section databases_postgresql
  po_server_cmd databases_01 "systemctl status postgresql --no-pager" 'systemctl'
  po_server_cmd databases_02 "pg_lsclusters" 'pg_lsclusters'
  po_server_cmd databases_03 "sudo -u postgres psql -c 'select datname, usename, client_addr, state, count(*) from pg_stat_activity group by 1,2,3,4 order by count(*) desc;'" 'runuser psql'
  po_server_cmd databases_04 "sudo -u postgres psql -c 'select datname, pg_size_pretty(pg_database_size(datname)) from pg_database order by pg_database_size(datname) desc;'" 'runuser psql'
  po_server_cmd databases_05 "sudo journalctl -u postgresql --since '24 hours ago' --no-pager -n 200" 'journalctl'
}

run_server_databases_mysql() {
  po_server_section databases_mysql
  po_server_cmd databases_06 "systemctl status mysql mariadb --no-pager" 'systemctl'
  po_server_cmd databases_07 "sudo mysql -e 'SHOW FULL PROCESSLIST;'" 'mysql'
  po_server_cmd databases_08 "sudo mysqladmin status" 'mysqladmin'
  po_server_cmd databases_09 "sudo mysql -e \"SHOW VARIABLES LIKE 'max_connections'; SHOW STATUS LIKE 'Threads_connected';\"" 'mysql'
  po_server_cmd databases_10 "sudo journalctl -u mysql -u mariadb --since '24 hours ago' --no-pager -n 200" 'journalctl'
}

run_server_databases_redis() {
  po_server_section databases_redis
  po_server_cmd databases_11 "systemctl status redis redis-server --no-pager" 'systemctl'
  po_server_cmd databases_12 "redis-cli INFO server clients memory stats persistence" 'redis-cli'
  po_server_cmd databases_13 "redis-cli SLOWLOG GET 20" 'redis-cli'
  po_server_cmd databases_14 "sudo journalctl -u redis -u redis-server --since '24 hours ago' --no-pager -n 200" 'journalctl'
}

run_server_databases_suite() {
  run_server_databases_postgresql
  run_server_databases_mysql
  run_server_databases_redis
}
