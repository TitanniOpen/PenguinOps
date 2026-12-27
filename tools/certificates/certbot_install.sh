#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"

case "${1:-}" in
  --help|-h) printf '%s  %s [--yes]\n' "${M[usage]}" "$0"; exit ;;
  --yes|-y|'') ;;
  *) po_fail "${M[arguments]}"; exit 2 ;;
esac
(( $# <= 1 )) || { po_fail "${M[arguments]}"; exit 2; }
po_require_tools "${PO_ACTION_TOOLS[install]}" || exit 1
manager=$(po_package_manager) || { po_fail "${M[missing]} $PO_DOT apt-get / dnf"; exit 1; }
plan="$manager install -y certbot"
if [[ $manager == apt-get ]]; then plan="apt-get update && $plan"; fi
if [[ -z ${1:-} ]]; then po_confirm_action "${M[install]} Certbot" "$plan"; fi
po_require_sudo Certbot
if [[ $manager == apt-get ]]; then po_run_as_root apt-get update; fi
po_run_as_root "$manager" install -y certbot
po_ok "${M[done]} $PO_DOT Certbot"
