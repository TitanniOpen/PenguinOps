#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${PROJECT_ROOT}/lib/common.sh"
source "${PROJECT_ROOT}/checks/security/sudo.sh"

expected=$'# Managed by PenguinOps\nusuario ALL=(ALL:ALL) ALL'
[[ "$(po_sudo_build_rule usuario ALL n)" == "${expected}" ]]
expected=$'# Managed by PenguinOps\nusuario ALL=(ALL:ALL) NOPASSWD: /usr/bin/systemctl, /usr/bin/journalctl'
[[ "$(po_sudo_build_rule usuario '/usr/bin/systemctl, /usr/bin/journalctl' s)" == "${expected}" ]]

printf 'test_sudo_rules: OK\n'
