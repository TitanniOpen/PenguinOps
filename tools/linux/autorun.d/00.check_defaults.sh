#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
if [[ ${PO_AUTORUN_ALLOW_INSTALL:-false} == true ]]; then
  (
    source "$(dirname -- "${BASH_SOURCE[0]}")/../../../lib/common.sh"
    pm=$(po_package_manager) || { po_warn "${M[unsupported]}"; exit 1; }
    packages=()
    if ! po_command_exists ss; then
      if [[ $pm == apt-get ]]; then packages+=(iproute2); else packages+=(iproute); fi
    fi
    for cmd in eza nano; do po_command_exists "$cmd" || packages+=("$cmd"); done
    (( ${#packages[@]} )) || exit 0
    po_confirm_action "${M[install]}" "$pm install -y ${packages[*]}" || exit 1
    po_require_sudo "$pm" && po_run_as_root "$pm" install -y "${packages[@]}"
  )
fi
