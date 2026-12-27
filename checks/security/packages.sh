#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
run_packages_check() {
  local package
  local -a packages=(curl sudo rsync unzip lsof tmux)
  po_section "${M[packages]}"
  po_sec_clear_area Utilitarios
  po_require_tools "${packages[@]}" || :
  for package in "${packages[@]}"; do
    if po_command_exists "$package"; then po_sec_result "package-$package" ADEQUADO Utilitarios "$package"
    else
      po_sec_result "package-$package" ATENCAO Utilitarios "${M[missing]} $PO_DOT $package"
    fi
  done
}
