#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${PROJECT_ROOT}/lib/common.sh"

po_validate_positive_integer 1
po_validate_positive_integer 30
if po_validate_positive_integer 0; then exit 1; fi
if po_validate_positive_integer abc; then exit 1; fi
po_validate_username usuario-1
if po_validate_username 'bad user'; then exit 1; fi
[[ -n "$(po_original_user)" ]]
if PATH="$PROJECT_ROOT/lib" po_command_exists common.sh; then exit 1; fi
po_command_exists ulimit

printf 'test_common: OK\n'
