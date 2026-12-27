#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Only menu dispatchers opt in. A terminal alone never authorizes an installation.
PO_DEP_MODE=cli
declare -Ag PO_ACTION_TOOLS=(
  [inspect_docker]=docker [inspect_podman]=podman [docker]='docker jq'
  [upgrade]='docker curl jq flock sha256sum'
  [status]=systemctl [renew]=certbot [install]='manager elevated'
  [latest]='openssl cmp stat' [ca]=openssl [client]=openssl [ssh]=ssh-keygen
  [folder]='tar gzip realpath' [home]='tar gzip find realpath' [etc]='tar gzip elevated'
  [single_volume]='tar gzip realpath elevated' [volumes]='tar gzip realpath elevated'
  [routine]=getent
  [cleanup]='find realpath stat date'
  [sshd]='sshd elevated' [fail2ban]='fail2ban-client systemctl elevated'
  [updates]=manager [firewall]=elevated
  [sudo_audit]='sudo visudo' [sudo_verify]='visudo elevated'
  [sudo_grant]='usermod elevated' [sudo_revoke]='gpasswd elevated'
  [sudo_create]='visudo elevated' [sudo_remove]='visudo elevated'
  [admin_create]='useradd passwd getent elevated' [admin_key]='ssh-keygen runuser getent elevated'
  [transaction]='sshd systemctl systemd-run flock timeout elevated'
  [shell_write]='cmp sha256sum'
)
PO_ACTION_TOOLS[simulate]=${PO_ACTION_TOOLS[upgrade]}
PO_ACTION_TOOLS[one]=${PO_ACTION_TOOLS[upgrade]}
if [[ -e /sys/fs/selinux/enforce ]]; then PO_ACTION_TOOLS[transaction]+=' restorecon'; fi

po_firewall_available() {
  po_command_exists ufw || po_command_exists firewall-cmd || po_command_exists nft ||
    po_command_exists iptables-save || po_command_exists ip6tables-save
}

# Requirements are fixed words from the action and command catalogs, never shell code.
po_missing_tools() {
  local -n result_tools=$1
  shift
  local tool
  local -a requested
  read -r -a requested <<<"$*"
  result_tools=()
  for tool in "${requested[@]}"; do
    case $tool in
      elevated) if po_is_root || po_command_exists sudo; then continue; fi; tool=sudo ;;
      manager) po_package_manager >/dev/null && continue; tool=APT/DNF ;;
      compose)
        po_command_exists docker && docker compose version >/dev/null 2>&1 && continue
        tool='docker compose' ;;
      *) po_command_exists "$tool" && continue ;;
    esac
    if [[ " ${result_tools[*]} " != *" $tool "* ]]; then result_tools+=("$tool"); fi
  done
}

po_tools_available() {
  local -a absent
  po_missing_tools absent "$@"
  (( ! ${#absent[@]} ))
}

# A named context must be resolved with the user's CLI, never under sudo.
po_docker_target() {
  local endpoint=${DOCKER_HOST:-} context=${DOCKER_CONTEXT:-}
  if [[ -n $context || -z $endpoint ]]; then
    if [[ $context == default || ( -z $context && ! -e ${DOCKER_CONFIG:-${HOME:-}/.docker}/config.json ) ]]; then
      echo local
      return
    fi
    po_command_exists docker || return 1
    context=${context:-$(docker context show 2>/dev/null)} || return 1
    [[ -n $context ]] || return 1
    endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}' "$context" 2>/dev/null) || return 1
  fi
  case $endpoint in unix:///*) echo local ;; '') return 1 ;; *) echo remote ;; esac
}

# Consult only local metadata. Do not enable repositories or refresh them on a user's behalf.
po_package_candidate() {
  local manager=$1 package=$2 info version
  if [[ $manager == apt-get ]]; then
    po_command_exists apt-cache || return 1
    info=$(LC_ALL=C apt-cache policy "$package" 2>/dev/null) || return 1
    if [[ $info =~ Installed:[[:space:]]+([^[:space:]]+) && ${BASH_REMATCH[1]} != '(none)' ]]; then return 1; fi
    [[ $info =~ Candidate:[[:space:]]+([^[:space:]]+) ]] || return 1
    version=${BASH_REMATCH[1]}
    [[ $version != '(none)' ]] || return 1
    # Compose v1 is a standalone executable, not the CLI plugin.
    [[ $package != docker-compose || ${version#*:} =~ ^([2-9]|[1-9][0-9]+)\. ]]
  else
    LC_ALL=C "$manager" -q -C list --available "$package" 2>/dev/null |
      awk -v pkg="$package" 'index($1, pkg ".")==1 && (pkg!="docker-compose" || $2 ~ /^([0-9]+:)?([2-9]|[1-9][0-9]+)\./) {ok=1} END {exit !ok}'
  fi
}

po_tool_package() {
  local manager=$1 tool=$2 package deb rpm
  case $tool in
    docker) deb='docker-cli docker-ce-cli' ;;
    dockerd) deb='docker.io docker-ce'; rpm='moby-engine docker-ce' ;;
    'docker compose') deb='docker-compose-v2 docker-compose docker-compose-plugin'; rpm='docker-compose docker-compose-plugin' ;;
    ssh-keygen) deb=openssh-client; rpm=openssh-clients ;;
    sshd) deb=openssh-server ;;
    ip|ss) deb=iproute2; rpm=iproute ;;
    visudo|sudo) deb=sudo ;;
    fail2ban-client) deb=fail2ban ;;
    systemctl|systemd-run|systemd-analyze|systemd-cgtop|hostnamectl|journalctl) deb=systemd ;;
    resolvectl) deb=systemd-resolved ;;
    free|ps|top|uptime|vmstat|w|watch) deb=procps; rpm=procps-ng ;;
    iostat|mpstat) deb=sysstat ;;
    lscpu|lsblk|findmnt|swapon|dmesg|flock|runuser) deb=util-linux; rpm='util-linux util-linux-core' ;;
    mount) deb=mount; rpm=util-linux ;;
    last) deb='wtmpdb util-linux'; rpm=util-linux ;;
    lastb) deb=util-linux ;;
    lastlog) deb=login; rpm=shadow-utils ;;
    useradd|usermod|gpasswd) deb=passwd; rpm=shadow-utils ;;
    getent) deb=libc-bin; rpm=glibc-common ;;
    crontab) deb=cron; rpm=cronie ;;
    smartctl) deb=smartmontools ;;
    pvs|vgs|lvs) deb=lvm2 ;;
    zpool) deb=zfsutils-linux; rpm=zfs ;;
    pstree) deb=psmisc ;;
    firewall-cmd) deb=firewalld ;;
    nft) deb=nftables ;;
    iptables|iptables-save|ip6tables-save) deb=iptables; rpm=iptables-nft ;;
    conntrack) deb=conntrack; rpm=conntrack-tools ;;
    apachectl) deb=apache2; rpm=httpd ;;
    psql) deb=postgresql-client; rpm=postgresql ;;
    pg_lsclusters) deb=postgresql-common ;;
    mysql|mysqladmin) deb=default-mysql-client; rpm='mariadb mysql' ;;
    redis-cli) deb=redis-tools; rpm=redis ;;
    cmp) deb=diffutils ;;
    find|xargs) deb=findutils ;;
    awk) deb=gawk ;;
    restorecon) deb=policycoreutils ;;
    cat|cut|date|df|du|head|nproc|numfmt|realpath|sha256sum|sort|stat|tail|timeout|tr|uniq|who) deb=coreutils ;;
    podman|curl|jq|openssl|certbot|logrotate|lsof|nginx|tar|gzip|passwd|ufw|grep|sed|rsync|unzip|tmux) deb=$tool ;;
    *) return 1 ;;
  esac
  if [[ $manager != apt-get ]]; then deb=${rpm:-$deb}; fi
  for package in $deb; do
    if po_package_candidate "$manager" "$package"; then printf '%s\n' "$package"; return 0; fi
  done
  return 1
}

po_offer_install() {
  local manager tool package label target='' prefix='' can_install=1
  local -a packages=() manual=() install=()
  printf -v label '%s, ' "$@"
  po_warn "${M[missing]} $PO_DOT ${label%, }"
  if ! manager=$(po_package_manager); then po_warn "${M[manual_install]} $PO_DOT ${label%, }"; return 1; fi
  if ! po_is_root; then
    if po_command_exists sudo; then prefix='sudo -- '
    else po_warn "${M[need_root]}"; can_install=0; fi
  fi
  for tool in "$@"; do
    if [[ $tool == docker ]]; then
      target=$(po_docker_target) || target=unknown
      if [[ $target == local ]] && ! po_command_exists dockerd; then
        package=$(po_tool_package "$manager" dockerd) || { manual+=(Docker); continue; }
        if [[ $package == docker-ce ]]; then
          if po_package_candidate "$manager" docker-ce-cli; then packages+=(docker-ce docker-ce-cli)
          else manual+=(Docker); fi
          continue
        fi
        packages+=("$package")
        # Older distributions bundle the CLI in the engine package.
        if po_package_candidate "$manager" docker-cli; then packages+=(docker-cli); fi
        continue
      fi
    fi
    if ! package=$(po_tool_package "$manager" "$tool"); then manual+=("$tool"); continue; fi
    if [[ " ${packages[*]} " != *" $package "* ]]; then packages+=("$package"); fi
  done
  if (( ${#manual[@]} )); then po_warn "${M[manual_install]} $PO_DOT ${manual[*]}"; fi
  (( ${#packages[@]} )) || return 1
  install=("$manager" install "${packages[@]}")
  po_show_planned_command "${M[install]}" "$prefix${install[*]}"
  [[ $PO_DEP_MODE == menu && -t 0 && -t 1 && $can_install == 1 ]] || return 1
  po_warn "${M[install_notice]}"
  po_ask_yes_no "${M[install_now]}" || { po_info "${M[cancelled]}"; return 1; }
  po_require_sudo "${M[install]}" || { po_warn "${M[denied]}"; return 1; }
  po_run_as_root "${install[@]}" || { po_fail "${M[failed]} $PO_DOT ${M[install]}"; return 1; }
  hash -r
  if [[ $target == unknown ]] && po_command_exists docker; then
    target=$(po_docker_target) || { po_warn "${M[check_fail]} $PO_DOT Docker context"; return 1; }
    if [[ $target == local ]]; then po_require_tools dockerd || return 1; fi
  fi
}

po_require_tools() {
  local -a missing
  po_missing_tools missing "$@"
  (( ${#missing[@]} )) || return 0
  if [[ $PO_DEP_MODE == cli ]]; then po_offer_install "${missing[@]}" >&2; return 1; fi
  po_offer_install "${missing[@]}" || return 1
  po_missing_tools missing "$@"
  if (( ${#missing[@]} )); then po_fail "${M[missing]} $PO_DOT ${missing[*]}"; return 1; fi
}
