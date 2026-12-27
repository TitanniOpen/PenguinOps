#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Root-owned copies of this helper execute recovery independently of the terminal.
set -euo pipefail
TX_ROOT=""
PO_DOT="|"
TX_BASE=/var/lib/penguinops/security
TX_MARKER='# Managed by PenguinOps security'

# Recovery runs from a root-only copy, even when the checkout is gone.
if ! declare -p M &>/dev/null; then
  declare -A M=(
    [blocked]='Operation blocked'
    [check_access]='Cannot remove an SSH port rule automatically.'
    [check_fail]='Check failed'
    [done]=Completed
    [exists]='Destination exists or is unsafe'
    [fire_unsafe]='Unknown or conflicting firewall rules. Manual review required.'
    [inactive]='Service is inactive'
    [invalid]='Invalid input. Try again.'
    [missing]='Missing dependency'
    [need_root]='Administrator privileges required'
    [not_found]='Not found'
    [pending]='Recovery pending'
    [recovery_failed]='RECOVERY FAILED'
    [required_timer]='Unable to arm recovery. No change was applied.'
    [restore]='Previous configuration restored'
    [restore_manual]='Manual recovery as root'
    [review_ports]='Review all required application and SSH ports before enabling the firewall.'
    [sudo_abort]='Unmanaged file. Operation refused.'
    [timer]='Test a NEW SSH connection and sudo. Type CONFIRM to keep these changes within'
    [timer_check]='Did a new SSH login and sudo work? Keep the changes?'
    [yes]=yes
    [no]=no
    [transaction_error]='Operation incomplete. Check the recovery result above.'
    [usage]=Usage
  )
fi

tx_error() { printf '[FAIL] %s\n' "$*" >&2; }
tx_path() { printf '%s%s' "$TX_ROOT" "$1"; }
tx_sshd() {
  if command -v sshd >/dev/null; then command sshd "$@"
  elif [[ -x /usr/sbin/sshd ]]; then /usr/sbin/sshd "$@"
  else return 1; fi
}

tx_regular_target() {
  local file="$1" parent
  parent=$(dirname -- "$file")
  [[ ! -L "$file" && -d "$parent" && $(readlink -f -- "$parent") == "$parent" ]] || {
    tx_error "${M[exists]} $PO_DOT $file"; return 1;
  }
  [[ ! -e "$file" || -f "$file" ]]
}

tx_owned_config() {
  local file="$1"
  tx_regular_target "$file" || return 1
  [[ ! -e "$file" ]] || grep -qxF "$TX_MARKER" "$file" || {
    tx_error "${M[sudo_abort]} $PO_DOT $file"; return 1;
  }
}

tx_snapshot() {
  local dir="$1" key="$2" file="$3"
  if [[ -e "$file" ]]; then cp -a -- "$file" "$dir/$key.before"
  else touch "$dir/$key.absent"; fi
}

tx_restore_file() {
  local dir="$1" key="$2" file="$3"
  tx_regular_target "$file" || return 1
  if [[ -f "$dir/$key.absent" ]]; then
    [[ ! -L "$file" ]] || return 1
    rm -f -- "$file"
  else cp -a -- "$dir/$key.before" "$file"; fi
}

tx_service() {
  local candidate
  for candidate in ssh sshd; do
    if [[ $(systemctl show "$candidate" -p LoadState --value 2>/dev/null) == loaded ]]; then
      printf '%s\n' "$candidate"; return 0
    fi
  done
  return 1
}

tx_strip_ssh_block() {
  awk '
    $0 == "# BEGIN PenguinOps security" {if (inside) exit 1; inside=1; next}
    $0 == "# END PenguinOps security" {if (!inside) exit 1; inside=0; next}
    !inside {print}
    END {if (inside) exit 1}
  ' "$1"
}

tx_validate_ssh_settings() {
  local file="$1" line count=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == '#'* ]] && continue
    case "$line" in
      'PermitRootLogin no'|'PasswordAuthentication no'|'PubkeyAuthentication yes'|\
      'PermitEmptyPasswords no'|'X11Forwarding no'|'MaxAuthTries 4') count=$((count+1));;
      *) tx_error "${M[invalid]} $PO_DOT SSH"; return 1;;
    esac
  done <"$file"
  (( count > 0 ))
}

tx_ssh_matches() {
  local settings="$1" effective="$2" key expected actual
  while read -r key expected; do
    [[ -z "$key" || "$key" == '#'* ]] && continue
    actual=$(awk -v key="${key,,}" '$1 == key {print $2; exit}' "$effective")
    if [[ "$actual" != "$expected" ]]; then
      tx_error "${M[check_fail]} $PO_DOT $key ($actual / $expected) $PO_DOT Match/Include"
      return 1
    fi
  done <"$settings"
}

tx_firewall_guard() {
  local rules tool json
  if systemctl is-active --quiet firewalld; then
    tx_error "${M[fire_unsafe]} $PO_DOT firewalld"; return 1
  fi
  for tool in iptables-save ip6tables-save; do
    command -v "$tool" >/dev/null || { tx_error "${M[missing]} $PO_DOT $tool"; return 1; }
    rules=$("$tool") || return 1
    if ! awk '
      /^:/ {name=substr($1,2); if(name !~ /^(INPUT|OUTPUT|FORWARD|PREROUTING|POSTROUTING|ufw-.*|DOCKER.*)$/) bad=1}
      /^-A / {
        if($2 ~ /^ufw-/) next
        if($2 ~ /^DOCKER/ && $2 != "DOCKER-USER") next
        if($2 == "DOCKER-USER" && $0 ~ /-j RETURN$/) next
        if($2 ~ /^(INPUT|OUTPUT|FORWARD|PREROUTING|POSTROUTING)$/ && $0 ~ /-j (ufw-|DOCKER)/) next
        bad=1
      }
      END {exit bad?1:0}
    ' <<<"$rules"; then tx_error "${M[fire_unsafe]} $PO_DOT $tool"; return 1; fi
  done
  if command -v nft >/dev/null; then
    command -v jq >/dev/null || { tx_error "${M[missing]} $PO_DOT jq"; return 1; }
    json=$(nft -j list ruleset) || return 1
    if ! jq -e 'all(.nftables[] | select(has("table")) | .table;
      (.family == "ip" or .family == "ip6") and
      (.name == "filter" or .name == "nat" or .name == "mangle" or .name == "raw" or .name == "security" or .name == "docker-bridges")) and
      all(.nftables[] | select(has("chain")) | .chain;
        .table == "docker-bridges" or (.name | test("^(INPUT|OUTPUT|FORWARD|PREROUTING|POSTROUTING|ufw-.*|DOCKER.*)$")))' <<<"$json" >/dev/null; then
      tx_error "${M[fire_unsafe]} $PO_DOT nftables"; return 1
    fi
  fi
}

tx_ufw_commands() {
  local file="$1" mode="$2" action port protocol source extra
  local -a prefix=()
  [[ "$mode" != preview ]] || prefix=(--dry-run)
  while read -r action port protocol source extra; do
    [[ -n "$action" && "$action" != '#'* ]] || continue
    case "$action" in
      allow|delete)
        [[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || return 1
        [[ "$protocol" == tcp || "$protocol" == udp ]] || return 1
        [[ "$source" == any || "$source" =~ ^[a-fA-F0-9:./]+$ ]] || return 1
        [[ -z "$extra" ]] || return 1
        if [[ "$action" == allow ]]; then
          timeout 30 ufw "${prefix[@]}" allow from "$source" to any port "$port" proto "$protocol" || return 1
        else
          timeout 30 ufw "${prefix[@]}" --force delete allow from "$source" to any port "$port" proto "$protocol" || return 1
        fi;;
      incoming-deny|outgoing-allow|enable)
        [[ -z "$port$protocol$source$extra" ]] || return 1
        case "$action" in
          incoming-deny) timeout 30 ufw "${prefix[@]}" default deny incoming || return 1;;
          outgoing-allow) timeout 30 ufw "${prefix[@]}" default allow outgoing || return 1;;
          enable) timeout 30 ufw "${prefix[@]}" --force enable || return 1;;
        esac;;
      *) return 1;;
    esac
  done <"$file"
}

# Record membership of exactly one rule in both stores. Never reload an entire zone.
tx_firewalld_rule() {
  local dir=$1 action port protocol source zone extra family=ipv4
  [[ $(wc -l <"$dir/proposal") == 1 ]] || return 1
  read -r action port protocol source zone extra <"$dir/proposal" || return 1
  [[ -z $extra && $action =~ ^(allow|delete)$ && $port =~ ^[1-9][0-9]{0,4}$ &&
     $protocol =~ ^(tcp|udp)$ && $zone =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ ]] && (( port <= 65535 )) || return 1
  TX_FW_ZONE=$zone
  TX_FW_PORT=$port
  TX_FW_PROTOCOL=$protocol
  TX_FW_WANT=1
  [[ $action != delete ]] || TX_FW_WANT=0
  if [[ $source == any ]]; then
    TX_FW_RULE=port TX_FW_VALUE="$port/$protocol"
  else
    [[ $source =~ ^[a-fA-F0-9:.]+(/[0-9]{1,3})?$ ]] || return 1
    [[ $source != *:* ]] || family=ipv6
    TX_FW_RULE=rich-rule
    TX_FW_VALUE="rule family=\"$family\" source address=\"$source\" port port=\"$port\" protocol=\"$protocol\" accept"
  fi
}

tx_firewalld_query() {
  local store=$1 rc=0
  local -a flags=()
  [[ $store != permanent ]] || flags+=(--permanent)
  timeout 15 firewall-cmd "${flags[@]}" --zone="$TX_FW_ZONE" "--query-$TX_FW_RULE=$TX_FW_VALUE" >/dev/null || rc=$?
  case $rc in 0) echo 1 ;; 1) echo 0 ;; *) return 1 ;; esac
}

tx_firewalld_set() {
  local store=$1 target=$2 current operation=remove
  local -a flags=()
  [[ $store != permanent ]] || flags+=(--permanent)
  current=$(tx_firewalld_query "$store") || return 1
  [[ $current != "$target" ]] || return 0
  [[ $target == 0 || $target == 1 ]] || return 1
  [[ $target != 1 ]] || operation=add
  timeout 20 firewall-cmd "${flags[@]}" --zone="$TX_FW_ZONE" "--$operation-$TX_FW_RULE=$TX_FW_VALUE" || return 1
  [[ $(tx_firewalld_query "$store") == "$target" ]]
}

tx_firewalld_prepare() {
  local dir=$1 zones state
  tx_firewalld_rule "$dir" || return 1
  firewall-cmd --state >/dev/null || return 1
  if command -v ufw >/dev/null; then
    state=$(LC_ALL=C ufw status) || return 1
    [[ $state == *'Status: inactive'* ]] || return 1
  fi
  zones=$(firewall-cmd --get-active-zones) || return 1
  awk -v zone="$TX_FW_ZONE" '/^[^[:space:]]/ && $1==zone {ok=1} END {exit !ok}' <<<"$zones" || return 1
  tx_sshd -T >"$dir/ssh.before" || return 1
  grep -Eq '^port [0-9]+$' "$dir/ssh.before" || return 1
  if [[ $TX_FW_WANT == 0 && $TX_FW_PROTOCOL == tcp ]] && grep -qx "port $TX_FW_PORT" "$dir/ssh.before"; then
    tx_error "${M[check_access]}"; return 1
  fi
  printf 'firewalld\n' >"$dir/service" || return 1
  tx_firewalld_query runtime >"$dir/runtime.before" || return 1
  tx_firewalld_query permanent >"$dir/permanent.before" || return 1
}

tx_relabel() {
  if [[ -e /sys/fs/selinux/enforce ]]; then restorecon -- "$@" || return 1; fi
}

tx_save_service_state() {
  local dir="$1" service="$2"
  systemctl is-active "$service" >"$dir/service.active" || true
  systemctl is-enabled "$service" >"$dir/service.enabled" 2>/dev/null || true
  printf '%s\n' "$service" >"$dir/service"
}

tx_prepare() {
  local dir="$1" kind="$2" context="$3" main managed service state
  printf '%s\n' "$kind" >"$dir/kind"
  printf '%s\n' "$context" >"$dir/context"
  case "$kind" in
    ssh)
      main=$(tx_path /etc/ssh/sshd_config); managed=$(tx_path /etc/ssh/penguinops-hardening.conf)
      tx_regular_target "$main" && tx_owned_config "$managed" || return 1
      tx_validate_ssh_settings "$dir/proposal" || return 1
      tx_sshd -t || return 1
      service=$(tx_service) || { tx_error "${M[not_found]} $PO_DOT SSH"; return 1; }
      systemctl is-active --quiet "$service" || { tx_error "SSH $PO_DOT ${M[inactive]}"; return 1; }
      tx_save_service_state "$dir" "$service"
      tx_snapshot "$dir" main "$main" || return 1
      tx_snapshot "$dir" managed "$managed" || return 1
      if [[ -f "$managed" ]]; then
        tx_validate_ssh_settings "$managed" || return 1
        cat "$managed" "$dir/proposal" | awk -v marker="$TX_MARKER" '$0 != marker && !seen[$0]++' >"$dir/merged" || return 1
        mv "$dir/merged" "$dir/proposal" || return 1
      fi
      tx_strip_ssh_block "$main" >"$dir/main.body" || return 1
      { printf 'Include %s\n' "$dir/proposal"; cat "$dir/main.body"; } >"$dir/sshd.candidate"
      tx_sshd -t -f "$dir/sshd.candidate" || return 1
      local -a ctx=()
      [[ -z "$context" ]] || ctx=(-C "$context")
      tx_sshd -T -f "$dir/sshd.candidate" "${ctx[@]}" >"$dir/effective" || return 1
      tx_ssh_matches "$dir/proposal" "$dir/effective" || return 1
      if grep -qx 'PermitRootLogin no' "$dir/proposal"; then
        local root_context="user=root"
        [[ "$context" != *,* ]] || root_context+=",${context#*,}"
        tx_sshd -T -f "$dir/sshd.candidate" -C "$root_context" >"$dir/root.effective" || return 1
        [[ $(awk '$1=="permitrootlogin" {print $2}' "$dir/root.effective") == no ]] || {
          tx_error "${M[check_fail]} $PO_DOT Match root / PermitRootLogin no"; return 1;
        }
      fi;;
    firewalld) tx_firewalld_prepare "$dir" || return 1 ;;
    ufw)
      tx_firewall_guard || return 1
      tx_regular_target "$(tx_path /etc/default/ufw)" || return 1
      [[ -d $(tx_path /etc/ufw) && ! -L $(tx_path /etc/ufw) ]] || return 1
      tx_snapshot "$dir" ufw-dir "$(tx_path /etc/ufw)" || return 1
      tx_snapshot "$dir" ufw-default "$(tx_path /etc/default/ufw)" || return 1
      state=$(LC_ALL=C ufw status) || return 1
      if [[ "$state" == *'Status: active'* ]]; then printf 'active\n' >"$dir/ufw.state"
      elif [[ "$state" == *'Status: inactive'* ]]; then printf 'inactive\n' >"$dir/ufw.state"
      else return 1; fi
      tx_save_service_state "$dir" ufw
      tx_sshd -T >"$dir/ssh.before" || { tx_error "${M[check_fail]} $PO_DOT SSH"; return 1; }
      local sshport
      while read -r sshport; do
        if grep -Eq "^delete $sshport tcp " "$dir/proposal"; then tx_error "${M[check_access]}"; return 1; fi
        if grep -Eq '^(enable|incoming-deny)$' "$dir/proposal" && ! grep -Eq "^allow $sshport tcp " "$dir/proposal"; then
          tx_error "${M[review_ports]} ($sshport)"; return 1
        fi
      done < <(awk '$1=="port" {print $2}' "$dir/ssh.before")
      tx_ufw_commands "$dir/proposal" preview || return 1;;
    fail2ban)
      managed=$(tx_path /etc/fail2ban/jail.d/99-penguinops-sshd.local)
      tx_owned_config "$managed" || return 1
      # Only a port list is accepted; the helper owns the rest of the jail definition.
      [[ $(cat "$dir/proposal") =~ ^[0-9]+(,[0-9]+)*$ ]] || return 1
      local port
      local -a ports=()
      IFS=, read -r -a ports <"$dir/proposal"
      for port in "${ports[@]}"; do [[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || return 1; done
      tx_snapshot "$dir" managed "$managed" || return 1
      tx_save_service_state "$dir" fail2ban;;
    *) return 1;;
  esac
}

tx_perform() {
  local dir="$1" kind service managed main
  kind=$(cat "$dir/kind"); service=$(cat "$dir/service")
  case "$kind" in
    ssh)
      managed=$(tx_path /etc/ssh/penguinops-hardening.conf); main=$(tx_path /etc/ssh/sshd_config)
      { printf '%s\n' "$TX_MARKER"; cat "$dir/proposal"; } >"$dir/settings.install"
      install -m 0600 "$dir/settings.install" "$managed" || return 1
      { printf '# BEGIN PenguinOps security\nInclude %s\n# END PenguinOps security\n' "$managed"; cat "$dir/main.body"; } >"$dir/main.install"
      cat "$dir/main.install" >"$main" || return 1
      tx_relabel "$main" "$managed" || return 1
      tx_sshd -t || return 1
      local context
      local -a ctx=()
      context=$(cat "$dir/context"); [[ -z "$context" ]] || ctx=(-C "$context")
      tx_sshd -T "${ctx[@]}" >"$dir/effective.after" || return 1
      tx_ssh_matches "$dir/proposal" "$dir/effective.after" || return 1
      timeout 30 systemctl reload "$service" && systemctl is-active --quiet "$service";;
    firewalld)
      tx_firewalld_rule "$dir" || return 1
      tx_firewalld_set runtime "$TX_FW_WANT" ;;
    ufw)
      tx_ufw_commands "$dir/proposal" apply || return 1
      LC_ALL=C ufw status verbose;;
    fail2ban)
      managed=$(tx_path /etc/fail2ban/jail.d/99-penguinops-sshd.local)
      { printf '%s\n[sshd]\nenabled = true\nbackend = systemd\nport = ' "$TX_MARKER"; cat "$dir/proposal"; printf '\n'; } >"$dir/jail.install"
      install -m 0600 "$dir/jail.install" "$managed" || return 1
      tx_relabel "$managed" || return 1
      fail2ban-client -t || return 1
      if systemctl is-active --quiet fail2ban; then timeout 30 fail2ban-client reload || return 1
      else timeout 30 systemctl enable --now fail2ban || return 1; fi
      fail2ban-client status sshd >/dev/null;;
  esac
}

tx_restore_service() {
  local dir="$1" service="$2" active enabled
  active=$(cat "$dir/service.active"); enabled=$(cat "$dir/service.enabled")
  if [[ "$enabled" == disabled ]]; then timeout 30 systemctl disable "$service" || return 1; fi
  if [[ "$active" != active ]]; then timeout 30 systemctl stop "$service" || return 1
  else timeout 30 systemctl restart "$service" || return 1; fi
}

tx_rollback_body() {
  local dir="$1" kind service
  kind=$(cat "$dir/kind"); service=$(cat "$dir/service")
  case "$kind" in
    ssh)
      tx_restore_file "$dir" main "$(tx_path /etc/ssh/sshd_config)" || return 1
      tx_restore_file "$dir" managed "$(tx_path /etc/ssh/penguinops-hardening.conf)" || return 1
      tx_sshd -t && timeout 30 systemctl reload "$service";;
    firewalld)
      tx_firewalld_rule "$dir" || return 1
      local failed=0
      tx_firewalld_set runtime "$(<"$dir/runtime.before")" || failed=1
      if [[ -e $dir/saving ]]; then tx_firewalld_set permanent "$(<"$dir/permanent.before")" || failed=1; fi
      return "$failed" ;;
    ufw)
      # Restore only UFW files; never flush the Docker ruleset.
      cp -a "$dir/ufw-dir.before/." "$(tx_path /etc/ufw)/" || return 1
      tx_restore_file "$dir" ufw-default "$(tx_path /etc/default/ufw)" || return 1
      if [[ $(cat "$dir/ufw.state") == active ]]; then timeout 30 ufw --force enable
      else timeout 30 ufw --force disable; fi;;
    fail2ban)
      tx_restore_file "$dir" managed "$(tx_path /etc/fail2ban/jail.d/99-penguinops-sshd.local)" || return 1
      tx_restore_service "$dir" "$service";;
  esac
}

tx_finish() {
  local dir="$1" choice="$2" state fd
  [[ -f "$dir/state" ]] || { tx_error "${M[blocked]}"; return 1; }
  exec {fd}>"$dir/operation.lock"
  flock "$fd"
  state=$(cat "$dir/state")
  if [[ "$choice" != restore && "$state" != pending ]]; then
    flock -u "$fd"; exec {fd}>&-
    [[ "$choice" == rollback && "$state" == restored ]]; return
  fi
  if [[ $choice == commit && $(<"$dir/kind") == firewalld ]]; then
    if ! tx_firewalld_rule "$dir" || [[ $(tx_firewalld_query runtime) != "$TX_FW_WANT" ]] ||
        [[ $(tx_firewalld_query permanent) != "$(<"$dir/permanent.before")" ]] ||
        ! touch "$dir/saving" || ! tx_firewalld_set permanent "$TX_FW_WANT"; then
      choice=rollback
    fi
  fi
  if [[ "$choice" == commit ]]; then
    printf 'committed\n' >"$dir/state"
  elif tx_rollback_body "$dir"; then
    printf 'restored\n' >"$dir/state"
    printf '[INFO] %s / %s\n' "${M[restore]}" "$dir"
  else
    printf 'recovery-failed\n' >"$dir/state"
    tx_error "${M[recovery_failed]} $PO_DOT $dir"
    flock -u "$fd"; exec {fd}>&-; return 1
  fi
  flock -u "$fd"; exec {fd}>&-
}

tx_check_dir() {
  local dir="$1"
  [[ "$dir" == "$TX_BASE"/operation.* && ! -L "$dir" && -d "$dir" &&
     $(readlink -f "$dir") == "$dir" && $(stat -c '%u:%a' "$dir") == 0:700 ]]
}

tx_exit() {
  local status=$?
  trap - EXIT INT TERM HUP
  if [[ -n "${TX_PENDING:-}" && -f "$TX_PENDING/state" && $(cat "$TX_PENDING/state") == pending ]]; then
    tx_finish "$TX_PENDING" rollback || status=1
  fi
  exit "$status"
}

tx_apply() {
  local kind="$1" proposal="$2" context="${3:-}" dir parent key tool
  [[ "$kind" == ssh || "$kind" == ufw || "$kind" == firewalld || "$kind" == fail2ban ]] || return 2
  [[ -f "$proposal" && ! -L "$proposal" && $(stat -c %s "$proposal") -le 16384 ]] || return 2
  [[ "$context" != *$'\n'* ]] || return 2
  for tool in flock timeout systemctl systemd-run; do command -v "$tool" >/dev/null || return 1; done
  [[ $(systemctl show -p SystemState --value) == running || $(systemctl show -p SystemState --value) == degraded ]] || {
    tx_error "${M[missing]} $PO_DOT systemd"; return 1;
  }
  umask 077
  parent="$TX_BASE"
  while [[ "$parent" != / ]]; do [[ ! -L "$parent" ]] || return 1; parent=$(dirname "$parent"); done
  install -d -m 0700 "$TX_BASE" || return 1
  [[ $(readlink -f "$TX_BASE") == "$TX_BASE" && $(stat -c %u "$TX_BASE") == 0 ]] || return 1
  exec {TX_GLOBAL_LOCK}>"$TX_BASE/transaction.lock"
  flock -n "$TX_GLOBAL_LOCK" || { tx_error "${M[blocked]} $PO_DOT transaction.lock"; return 1; }
  # A killed session may have left a timer waiting to restore its transaction.
  local existing
  for existing in "$TX_BASE"/operation.*/state; do
    [[ ! -f "$existing" ]] || [[ $(cat "$existing") != pending && $(cat "$existing") != recovery-failed ]] || {
      tx_error "${M[pending]} $PO_DOT $(dirname "$existing")"; return 1;
    }
  done
  dir=$(mktemp -d "$TX_BASE/operation.XXXXXXXX")
  cp -- "$proposal" "$dir/proposal" || return 1
  install -m 0700 "${BASH_SOURCE[0]}" "$dir/transaction.sh" || return 1
  printf '%s\nbash %q restore %q\n' "${M[restore_manual]}" "$dir/transaction.sh" "$dir" >"$dir/RESTORE.txt"
  for key in blocked check_access check_fail 'done' exists fire_unsafe inactive invalid missing need_root not_found pending recovery_failed required_timer restore restore_manual review_ports sudo_abort timer timer_check yes no transaction_error usage; do
    printf '%s\t%s\n' "$key" "${M[$key]}"
  done >"$dir/messages.tsv" || return 1
  tx_prepare "$dir" "$kind" "$context" || { tx_error "${M[check_fail]} $PO_DOT $dir"; return 1; }
  tx_execute "$dir" "$kind"
}

tx_bounded_perform() {
  timeout --kill-after=5s 120 /bin/bash "$1/transaction.sh" perform "$1"
}

# A lost connection must never count as a successful login test.
tx_confirm_access() {
  local LC_ALL=C.UTF-8 remaining=$1 reply
  (( remaining > 0 )) || return 1
  if [[ $PO_CONFIRM_FLAG == --no-confirms ]]; then
    printf '%s [%s/%s] (%s) %ss > ' "${M[timer_check]}" "${M[yes]^}" "${M[no]^}" "${M[no]}" "$remaining"
    IFS= read -r -t "$remaining" reply || return 1
    [[ ${reply,,} == "${M[yes]}" || ${reply,,} == "${M[yes]:0:1}" ]]
    return
  fi
  printf '%s %ss > ' "${M[timer]}" "$remaining"
  IFS= read -r -t "$remaining" reply && [[ $reply == CONFIRM ]]
}

tx_execute() {
  local dir="$1" kind="$2" unit fd started remaining
  printf 'Backup: %s\n' "$dir"
  printf 'pending\n' >"$dir/state"
  TX_PENDING="$dir"
  trap tx_exit EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  unit="po-security-${dir##*.}"
  printf '%s\n' "$unit" >"$dir/unit"
  started=$SECONDS
  # Arm before applying, including Fail2ban, to recover after SIGKILL too.
  if ! systemd-run --quiet --unit "$unit" --on-active=300s --timer-property=AccuracySec=1s \
      /bin/bash "$dir/transaction.sh" rollback "$dir"; then
    printf 'not-applied\n' >"$dir/state"; TX_PENDING=""
    tx_error "${M[required_timer]}"; return 1
  fi
  exec {fd}>"$dir/operation.lock"
  flock "$fd"
  # A bounded child releases this lock even when killed or disconnected.
  local result=0
  tx_bounded_perform "$dir" || result=$?
  flock -u "$fd"; exec {fd}>&-
  if (( result != 0 )); then tx_error "${M[check_fail]}"; tx_finish "$dir" rollback; return 1; fi
  if [[ "$kind" != fail2ban ]]; then
    remaining=$((300 - (SECONDS - started)))
    if ! tx_confirm_access "$remaining"; then
      tx_finish "$dir" rollback; return 1
    fi
  fi
  tx_finish "$dir" commit && [[ $(<"$dir/state") == committed ]] || { tx_error "${M[transaction_error]}"; return 1; }
  systemctl stop "$unit.timer" || true
  TX_PENDING=""
  printf '[ OK ] %s / %s\n' "${M[done]}" "$dir"
}

main() {
  [[ $EUID == 0 ]] || { tx_error "${M[need_root]}"; return 1; }
  TX_ROOT=""; TX_BASE=/var/lib/penguinops/security
  local folder lang key value PO_CONFIRM_FLAG=''
  folder=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  if [[ -r $folder/messages.tsv ]] && tx_check_dir "$folder"; then
    while IFS=$'\t' read -r key value; do
      [[ $key =~ ^[a-z_0-9]+$ && -n $value ]] && M[$key]=$value
    done <"$folder/messages.tsv"
  elif [[ ${1:-} == apply && -r $folder/../../lib/common.sh ]]; then
    lang=${5:-en-US}
    source "$folder/../../lib/common.sh"
    po_language "$lang" || return 2
  fi
  case "${1:-}" in
    apply)
      [[ $# -ge 3 && $# -le 6 ]] || return 2
      if (( $# == 6 )); then
        [[ $6 == --no-confirms ]] || return 2
        PO_CONFIRM_FLAG=$6
      fi
      tx_apply "$2" "$3" "${4:-}";;
    rollback|restore|perform)
      [[ $# == 2 ]] && tx_check_dir "$2" || return 2
      if [[ "$1" == restore ]]; then
        exec {TX_RESTORE_LOCK}>"$TX_BASE/transaction.lock"
        flock -n "$TX_RESTORE_LOCK" || { tx_error "${M[blocked]} $PO_DOT transaction.lock"; return 1; }
      fi
      if [[ "$1" == perform ]]; then
        [[ $(cat "$2/state") == pending ]] || return 1
        tx_perform "$2"
      else tx_finish "$2" "$1"; fi;;
    inspect-firewall) tx_firewall_guard;;
    preview-ufw) [[ $# == 2 && -f "$2" && ! -L "$2" ]] || return 2; tx_ufw_commands "$2" preview;;
    *) tx_error "${M[usage]} $PO_DOT apply KIND FILE [CONTEXT [LANG [--no-confirms]]] | rollback DIR"; return 2;;
  esac
}
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then main "$@"; fi
