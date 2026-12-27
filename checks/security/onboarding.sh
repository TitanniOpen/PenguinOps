#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

po_admin_guided() {
  local choice user key input result=0 group tags='sudo change'
  po_menu_header "${M[admin]}" "${M[screen_admin]}" '' "${M[nav_security]}"
  po_menu_row 1 "${M[admin_select]}"
  if ! po_tools_available "${PO_ACTION_TOOLS[admin_create]}"; then tags+=' unavailable'; fi
  po_menu_row 2 "${M[admin_create]}" "$tags"
  po_menu_back
  po_sec_choice choice || return 0
  case "$choice" in
    1) po_sec_select_user || return 1;;
    2)
      po_require_tools "${PO_ACTION_TOOLS[admin_create]}" || return 1
      po_sec_read user "${M[user]} $PO_ARROW " || return 1
      if ! po_validate_username "$user" || [[ "$user" == root ]]; then po_warn "${M[invalid]}"; return 1; fi
      if ! po_sec_action account "${M[admin_create]} ($user, passwd)" \
          env "PO_LANG=$PO_LANG" bash "${PROJECT_ROOT}/tools/security/admin.sh" create "$user"; then return 1; fi
      PO_SEC_USER="$user";;
    0) return 125;;
    *) return 1;;
  esac
  po_sec_clear_area Administrador
  po_sec_result admin-account ADEQUADO Administrador "${M[user]} $PO_SEC_USER"
  if po_sec_ask "${M[admin_ssh]}"; then
    po_require_tools "${PO_ACTION_TOOLS[admin_key]}" || return 1
    key=$(mktemp) || return 1
    chmod 0600 "$key"
    if ! po_sec_read input "${M[admin_input]} $PO_ARROW "; then rm -f -- "$key"; return 1; fi
    if [[ -f "$input" && ! -L "$input" ]]; then
      cp -- "$input" "$key" || { rm -f -- "$key"; return 1; }
    else printf '%s\n' "$input" >"$key"; fi
    # Validation also runs again in the privileged helper.
    if ! admin_validate_key "$key"; then po_warn "${M[invalid]}"; rm -f -- "$key"; return 1; fi
    ssh-keygen -lf "$key"
    po_sec_action admin-key "${M[admin_add]} $PO_DOT $PO_SEC_USER" \
      env "PO_LANG=$PO_LANG" bash "${PROJECT_ROOT}/tools/security/admin.sh" key "$PO_SEC_USER" "$key" || result=1
    rm -f -- "$key"
  fi
  (( !PO_SEC_EOF )) || return 0
  group=$(po_admin_group) || return 1
  if po_sec_ask "${M[admin_grant]} $group ($PO_SEC_USER)?"; then
    po_require_tools sudo visudo usermod || return 1
    if ! id -nG "$PO_SEC_USER" | tr ' ' '\n' | grep -qx "$group"; then
      po_sec_action admin-sudo "${M[sudo_grant]} $group $PO_DOT $PO_SEC_USER" usermod -aG "$group" "$PO_SEC_USER" || result=1
    else po_info "${M[unchanged]} $PO_DOT $group"; fi
    po_sec_privilege "${M[sudo_verify]}" && po_run_as_root visudo -c || result=1
  fi
  run_sudo_check "$PO_SEC_USER"
  (( !PO_SEC_EOF )) || return 0
  po_sec_verify_access || :
  return "$result"
}

po_security_onboarding() {
  local module
  if po_sec_ask "${M[admin]}?"; then
    po_admin_guided || { (( $? == 125 )) || po_warn "${M[failed]} $PO_DOT ${M[admin]}"; }
  fi
  for module in sshd firewall fail2ban updates docker; do
    (( !PO_SEC_EOF )) || break
    if po_sec_ask "${M[area]} $PO_DOT ${M[$module]}"; then
      po_run_named_module "$module" || po_warn "${M[failed]} $PO_DOT $module"
    else po_sec_result "skipped-$module" 'NAO VERIFICADO' Onboarding "${M[skip]} $PO_DOT $module"; fi
  done
}
