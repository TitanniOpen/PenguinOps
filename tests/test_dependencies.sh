#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../bin/po-menu.sh"
source "$PROJECT_ROOT/checks/server.sh"

unset DOCKER_CONTEXT DOCKER_HOST
DOCKER_CONFIG=/nonexistent/penguinops
po_detect_distro() { echo debian; }
po_is_root() { return 1; }
po_command_exists() { [[ " ${missing_commands:-} " != *" $1 "* ]]; }
po_require_sudo() { echo UNEXPECTED-SUDO; exit 41; }
po_run_as_root() { echo UNEXPECTED-INSTALL; exit 42; }
apt-get() { echo UNEXPECTED-APT; exit 43; }
apt-cache() {
  [[ $1 == policy ]] || return 1
  case $2 in
    docker-compose-v2|unknown|tmux) echo '  Candidate: (none)' ;;
    login) printf '  Installed: 1.0\n  Candidate: 1.0\n' ;;
    docker-compose) echo "  Candidate: ${compose_version:-2.26}" ;;
    *) echo '  Candidate: 1.0' ;;
  esac
}
dnf() { [[ $* == '-q -C list --available '* ]] && echo "${!#}.x86_64 2.0 repo"; }
dnf5() { dnf "$@"; }

# A CLI or redirected menu can display the plan but cannot consume a confirmation.
missing_commands='docker dockerd podman jq certbot'
shown=$(po_offer_install docker 'docker compose' podman jq <<<y || :)
[[ $shown == *'apt-get install docker.io docker-cli docker-compose podman jq'* && $shown != *UNEXPECTED* ]]
for host in tcp://remote:2376 ssh://remote; do
  shown=$(DOCKER_HOST=$host po_offer_install docker || :)
  [[ $shown == *'install docker-cli' && $shown != *docker.io* ]]
done
shown=$(DOCKER_CONTEXT=work DOCKER_HOST=unix:///var/run/docker.sock po_offer_install docker || :)
[[ $shown == *'install docker-cli' ]]
shown=$(po_open simulate <<<y)
[[ $shown == *'install docker.io docker-cli jq'* && $shown != *upgrade_container_image* && $shown != *UNEXPECTED* ]]
shown=$(po_run_named_module docker 2>&1)
[[ $shown == *'install docker.io docker-cli jq'* && $shown == *'Not applicable'* ]]
shown=$(missing_commands='ufw nft iptables-save ip6tables-save firewall-cmd ss' po_run_named_module firewall 2>&1 || :)
[[ $shown == *'install iproute2 ufw'* && $shown != *UNEXPECTED* ]]
po_tools_available "${PO_ACTION_TOOLS[volumes]}"
po_tools_available "${PO_ACTION_TOOLS[status]}"
! po_tools_available "${PO_ACTION_TOOLS[renew]}" || exit 1
[[ $(compose_version=1.29 po_tool_package apt-get 'docker compose') == docker-compose-plugin ]]
shown=$(po_offer_install tmux lastlog || :)
[[ $shown == *"${M[manual_install]}"* && $shown != *'apt-get install'* ]]

(
  po_detect_distro() { echo fedora; }
  shown=$(po_offer_install docker ss ssh-keygen iostat mpstat || :)
  [[ $shown == *'dnf5 install moby-engine docker-cli iproute openssh-clients sysstat' ]]
  missing_commands+=' dnf5'
  shown=$(po_offer_install podman || :)
  [[ $shown == *'dnf install podman' ]]
  po_detect_distro() { echo unknown; }
  shown=$(po_offer_install podman || :)
  [[ $shown == *"${M[manual_install]}"* && $shown != *'dnf install'* ]]
)

# Even a compound command whose final statement would succeed must never start.
(
  docker() { return 7; }
  export -f docker
  PO_SERVER_CONTINUE_ON_ERROR=0
  po_server_collect_group containers docker
  if po_server_run_command_body logs "${PO_SERVER_CMD_COMMANDS[8]}" >/dev/null; then exit 1; fi
)
po_server_run_command_body() { echo "RUN $5"; }
PO_SERVER_EXECUTE=1
if shown=$(po_server_run_module containers); then exit 1; fi
[[ $shown != *'RUN '* && $shown != *'command not found'* && $shown == *'install docker.io docker-cli docker-compose podman'* ]]
missing_commands='docker dockerd'
shown=$(po_server_run_module containers)
[[ $shown != *'RUN containers_09'* && $shown == *'RUN containers_11'* ]]
if shown=$(PO_SERVER_CONTINUE_ON_ERROR=0 po_server_run_module containers); then exit 1; fi
[[ $shown != *'RUN '* && $shown != *'podman'* ]]

missing_commands=''
docker() { [[ $* == 'compose version' ]] || exit 44; return 1; }
shown=$(po_server_run_module containers)
[[ $shown == *'install docker-compose'* && $shown != *'RUN containers_07'* && $shown == *'RUN containers_08'* ]]
PO_SERVER_EXECUTE=0
po_server_collect_group logs cleanup
missing_commands='logrotate journalctl'
shown=$(po_server_execute_selection 0 3 <<<$'14d\ny\nCONFIRM')
[[ $shown == *'install systemd logrotate'* && $shown != *'RUN '* && $shown != *UNEXPECTED* ]]
po_server_collect_module containers
missing_commands='docker dockerd'
shown=$(po_server_execute_selection 8 10 <<<y)
[[ $shown != *'RUN containers_09'* && $shown == *'RUN containers_11'* && $shown != *UNEXPECTED* ]]
printf 'test_dependencies: OK\n'
