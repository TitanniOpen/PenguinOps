#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
if [[ ${1:-} == --help || ${1:-} == -h ]]; then printf '%s  %s  (Certbot / %s)\n' "${M[usage]}" "$0" "${M[status]}"; exit; fi
(( ! $# )) || { po_fail "${M[arguments]}"; exit 2; }
po_require_tools "${PO_ACTION_TOOLS[status]}" || exit 1
po_section "Certbot $PO_DOT ${M[status]}"
systemctl status certbot.service certbot.timer --no-pager || systemctl list-timers --all 'certbot*' --no-pager
