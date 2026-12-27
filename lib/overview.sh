#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The home screen reads local statistics only. Package queries are opt-in.
po_host() {
  local host=localhost
  if [[ -r /proc/sys/kernel/hostname ]]; then read -r host </proc/sys/kernel/hostname || :; fi
  printf '%s %s %s %s %s %s %s\n' "$host" "$PO_DOT" "$(po_detect_distro)" "$PO_DOT" "$(id -un)" "$PO_DOT" "$PO_LANG"
}

po_meter() {
  local percent=${1%\%} fill='████████' rest='░░░░░░░░' count color=$PO_COLOR_LABEL
  [[ $percent =~ ^[0-9]{1,3}$ ]] || return 0
  (( percent <= 100 )) || percent=100
  count=$(((percent*8+50)/100))
  if (( percent >= 95 )); then color=$PO_COLOR_FAIL
  elif (( percent >= 80 )); then color=$PO_COLOR_WARN; fi
  printf '%s%s%s%s ' "$color" "${fill:0:count}" "${rest:count}" "$PO_COLOR_RESET"
}

po_overview() {
  local cpu='?' memory='?' disk='?' uptime='?' failed='?' updates='?' result manager status=0
  local ratio='?' prev_idle prev_total idle total
  if [[ -r /proc/stat ]]; then
    read -r prev_idle prev_total < <(awk 'NR==1 {printf "%.0f %.0f\n",$5+$6,$2+$3+$4+$5+$6+$7+$8+$9; exit}' /proc/stat)
    sleep 0.12
    read -r idle total < <(awk 'NR==1 {printf "%.0f %.0f\n",$5+$6,$2+$3+$4+$5+$6+$7+$8+$9; exit}' /proc/stat)
    if (( total > prev_total )); then cpu="$((100-100*(idle-prev_idle)/(total-prev_total)))%"; fi
  fi
  if [[ -r /proc/meminfo ]]; then
    read -r ratio memory < <(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END {if (t && a!="") printf "%d %.1f/%.1f GiB\n",100*(t-a)/t,(t-a)/1048576,t/1048576; else print "? ?"}' /proc/meminfo)
  fi
  if [[ -r /proc/uptime ]]; then uptime=$(awk '{printf "%dd %02dh %02dm",$1/86400,$1/3600%24,$1/60%60}' /proc/uptime); fi
  disk=$(df -lP / 2>/dev/null | awk 'NR==2 {print $5}') || disk='?'
  if po_command_exists systemctl && po_command_exists timeout; then
    failed=$(timeout 2 systemctl show -p NFailedUnits --value 2>/dev/null) || failed='?'
  fi
  local failed_color=$PO_COLOR_WARN
  if [[ $failed == 0 ]]; then failed_color=$PO_COLOR_OK
  elif [[ $failed =~ ^[1-9][0-9]*$ ]]; then failed_color=$PO_COLOR_FAIL; fi
  local failed_count="$failed_color${failed:-?}$PO_COLOR_RESET"
  if [[ ${1:-} == compact ]] && (( PO_HEIGHT < 22 )); then
    printf 'CPU %s  %s %s%%  / %s\n' "$cpu" "${M[memory]}" "$ratio" "${disk:-?}"
    if [[ $failed != 0 ]]; then printf '%s  %s\n' "${M[failed_units]}" "$failed_count"; fi
    return 0
  fi
  if [[ ${1:-} != menu || ! -t 1 ]]; then po_rule; fi
  if [[ $PO_SEP != - ]] && (( PO_WIDTH >= 80 )); then
    printf 'CPU '; po_meter "$cpu"; printf '%s   %s ' "$cpu" "${M[memory]}"
    po_meter "$ratio"; printf '%s   %s / ' "$memory" "${M[disk]}"
    po_meter "$disk"; printf '%s\n' "${disk:-?}"
  elif (( PO_WIDTH < 66 )); then
    printf 'CPU  %s    %s /  %s\n%s  %s\n' "$cpu" "${M[disk]}" "${disk:-?}" \
      "${M[memory]}" "$memory"
  else
    printf '%sCPU%s  %s    %s  %s    %s /  %s\n' "$PO_COLOR_LABEL" "$PO_COLOR_RESET" "$cpu" "${M[memory]}" "$memory" "${M[disk]}" "${disk:-?}"
  fi
  if (( PO_WIDTH < 58 )); then
    printf '%s  %s\n%s  %s\n' "${M[uptime]}" "$uptime" "${M[failed_units]}" "$failed_count"
  else
    printf '%s  %s    %s  %s\n' "${M[uptime]}" "$uptime" "${M[failed_units]}" "$failed_count"
  fi
  if [[ ${1:-} != compact ]]; then
    if manager=$(po_package_manager) && po_command_exists timeout; then
      case "$manager" in
        apt-get)
          if result=$(LC_ALL=C timeout 8 apt-get -s upgrade 2>/dev/null); then
            updates=$(awk '/^Inst / {n++} END {print n+0}' <<<"$result")
          fi ;;
        dnf*)
          local check='check-update'
          [[ $manager != dnf5 ]] || check='check-upgrade'
          LC_ALL=C timeout 8 "$manager" -C "$check" >/dev/null 2>&1 || status=$?
          case "$status" in 100) updates=${M[yes]} ;; 0) updates=${M[no]} ;; esac ;;
      esac
    fi
    printf '%s  %s  (%s)\n' "${M[updates]}" "$updates" "${M[cached]}"
    po_host
  fi
  po_rule
}
