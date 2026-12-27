#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

run_server_web_servers() {
  po_server_section web_servers
  po_server_cmd web_01 "sudo nginx -t" 'nginx'
  po_server_cmd web_02 "find /etc/nginx/sites-enabled -maxdepth 1 \\( -type l -o -type f \\) -print 2>/dev/null" 'find'
  po_server_cmd web_03 "systemctl status nginx --no-pager" 'systemctl'
  po_server_cmd web_04 "sudo apachectl configtest" 'apachectl'
  po_server_cmd web_05 "sudo apachectl -S" 'apachectl'
  po_server_cmd web_06 "systemctl status apache2 httpd --no-pager" 'systemctl'
}

run_server_web_tls() {
  po_server_section web_tls
  po_server_cmd web_07 "sudo ss -tlpn 'sport = :80 or sport = :443 or sport = :8080 or sport = :8443'" 'ss'
  po_server_cmd web_08 "curl -I --max-time 5 http://127.0.0.1/" 'curl'
  po_server_cmd web_09 "curl -kI --max-time 5 https://127.0.0.1/" 'curl'
  po_server_cmd web_10 "sudo find /etc/letsencrypt/live -name fullchain.pem -print -exec openssl x509 -noout -subject -issuer -dates -in {} \\;" 'find openssl'
  po_server_cmd web_11 "sudo certbot certificates" 'certbot'
  po_server_cmd web_12 "sudo tail -n 200 /var/log/letsencrypt/letsencrypt.log" 'tail'
}

run_server_web_logs() {
  po_server_section web_logs
  po_server_cmd web_13 "sudo awk '{print \$1}' /var/log/nginx/access.log | sort | uniq -c | sort -nr | head -n 30" 'awk sort uniq head'
  po_server_cmd web_14 "sudo tail -n 200 /var/log/nginx/error.log" 'tail'
  po_server_cmd web_15 "sudo awk '{print \$1}' /var/log/apache2/access.log | sort | uniq -c | sort -nr | head -n 30" 'awk sort uniq head'
  po_server_cmd web_16 "sudo tail -n 200 /var/log/apache2/error.log" 'tail'
}

run_server_web_suite() {
  run_server_web_servers
  run_server_web_tls
  run_server_web_logs
}
