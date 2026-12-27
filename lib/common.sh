#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Shared by standalone commands and by the optional interactive shell setup.
# On Debian, unprivileged logins often omit the directories containing UFW and visudo.
for po_sbin in /usr/sbin /sbin; do
  if [[ -d $po_sbin && :$PATH: != *":$po_sbin:"* ]]; then PATH+=":$po_sbin"; fi
done
unset po_sbin
declare -ag PO_SUMMARY=()
declare -Ag M=()
PO_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PO_LANGUAGES=(en-US pt-BR es de fr it zh-CN)
# Only an explicit command-line flag may skip the typed confirmation.
PO_CONFIRM_FLAG=''

po_language() {
  local lang="$1" file key value
  case "$lang" in
    en-US|pt-BR|es|de|fr|it|zh-CN) ;;
    *) printf 'Unknown language: %s (%s)\n' "$lang" "${PO_LANGUAGES[*]}" >&2; return 2 ;;
  esac
  M=()
  for file in en-US "$lang"; do
    if [[ ! -r "$PO_LIB/../locales/$file.tsv" ]]; then
      printf 'Missing catalog: %s\n' "$file" >&2
      [[ $file != en-US ]] || return 1
      lang=en-US
      break
    fi
    while IFS=$'\t' read -r key value; do
      [[ $key =~ ^[a-z][a-z0-9_]*$ && -n $value ]] || continue
      M[$key]=$value
    done <"$PO_LIB/../locales/$file.tsv"
    [[ $file != "$lang" ]] || break
  done
  export PO_LANG="$lang"
}
po_language "${PO_LANG:-en-US}" || po_language en-US

po_init_colors() {
  PO_COLOR_RESET="" PO_COLOR_BOLD="" PO_COLOR_DIM="" PO_COLOR_SECTION=""
  PO_COLOR_OK="" PO_COLOR_LABEL="" PO_COLOR_NUMBER=""
  PO_COLOR_WARN="" PO_COLOR_FAIL=""
  PO_HEADER_BORDER="" PO_HEADER_ACCENT="" PO_HEADER_WHITE="" PO_HEADER_ACTIVE="" PO_HEADER_HINT=""
  PO_ARROW=">" PO_SEP="-" PO_DOT="|"
  if [[ -t 1 && ${TERM:-dumb} != dumb && $TERM != unknown ]]; then
    if [[ ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} =~ [Uu][Tt][Ff]-?8 ]]; then
      PO_ARROW="›" PO_SEP="─" PO_DOT="·"
    fi
  elif [[ -z ${FORCE_COLOR:-} ]]; then return 0
  fi
  [[ -z ${NO_COLOR:-} ]] || return 0
  PO_COLOR_RESET=$'\033[0m' PO_COLOR_BOLD=$'\033[1m' PO_COLOR_DIM=$'\033[2m'
  PO_COLOR_SECTION=$'\033[1;36m' PO_COLOR_OK=$'\033[1;32m'
  PO_COLOR_LABEL=$'\033[36m' PO_COLOR_NUMBER=$'\033[1;36m'
  PO_COLOR_WARN=$'\033[1;33m' PO_COLOR_FAIL=$'\033[1;31m'
  if [[ ${COLORTERM:-} == truecolor || ${COLORTERM:-} == 24bit || ${TERM:-} == *-direct ]]; then
    PO_HEADER_BORDER=$'\033[38;2;115;125;137m' PO_HEADER_ACCENT=$'\033[1;38;2;125;211;252m'
    PO_HEADER_WHITE=$'\033[38;2;255;255;255m' PO_HEADER_ACTIVE=$'\033[1;38;2;255;255;255;48;2;29;78;216m'
    PO_HEADER_HINT=$'\033[38;2;175;183;194m'
  elif [[ ${TERM:-} == *256color* ]]; then
    PO_HEADER_BORDER=$'\033[38;5;244m' PO_HEADER_ACCENT=$'\033[1;38;5;117m'
    PO_HEADER_WHITE=$'\033[38;5;231m' PO_HEADER_ACTIVE=$'\033[1;38;5;231;48;5;26m'
    PO_HEADER_HINT=$'\033[38;5;249m'
  else
    PO_HEADER_BORDER=$'\033[90m' PO_HEADER_ACCENT=$'\033[1;96m'
    PO_HEADER_WHITE=$'\033[97m' PO_HEADER_ACTIVE=$'\033[1;97;44m' PO_HEADER_HINT=$'\033[37m'
  fi
}
po_init_colors
source "$PO_LIB/keyboard.sh"

po_width() {
  local size=''
  PO_WIDTH=${COLUMNS:-}
  PO_HEIGHT=${LINES:-}
  if [[ -t 1 && ( -z $PO_WIDTH || -z $PO_HEIGHT ) ]] && command -v stty >/dev/null; then
    # Duplicate the terminal before command substitution replaces stdout with a pipe.
    { size=$(stty size 2>/dev/null) || size=''; } <&1
    PO_WIDTH=${PO_WIDTH:-${size##* }}
    PO_HEIGHT=${PO_HEIGHT:-${size%% *}}
  fi
  [[ $PO_WIDTH =~ ^[1-9][0-9]{0,3}$ ]] || PO_WIDTH=80
  [[ $PO_HEIGHT =~ ^[1-9][0-9]{0,3}$ ]] || PO_HEIGHT=24
  if (( PO_WIDTH > 120 )); then PO_WIDTH=120; fi
}

po_rule() {
  local line
  po_width
  printf -v line '%*s' "$PO_WIDTH" ''
  printf '%s%s%s' "$PO_COLOR_DIM" "${line// /$PO_SEP}" "$PO_COLOR_RESET"
  po_menu_line
}

po_section() { printf '\n%s%s%s\n' "$PO_COLOR_SECTION" "$1" "$PO_COLOR_RESET"; }
po_message() {
  local color
  case "$1" in
    OK|ok) color=$PO_COLOR_OK ;;
    WARN|attention|unknown) color=$PO_COLOR_WARN ;;
    FAIL) color=$PO_COLOR_FAIL ;;
    na) color=$PO_COLOR_DIM ;;
    *) color=$PO_COLOR_LABEL ;;
  esac
  printf '%s[%s]%s %s\n' "$color" "${3:-$1}" "$PO_COLOR_RESET" "$2"
}
po_info() { po_message INFO "$1"; }
po_ok() { po_message OK "$1" ' OK '; }
po_warn() { po_message WARN "$1"; }
po_fail() { po_message FAIL "$1" >&2; }

po_result_count() {
  local color=${3:-$PO_COLOR_BOLD}
  if [[ $1 == 0 ]]; then color=$PO_COLOR_DIM; fi
  printf '  %s%3d  %s%s\n' "$color" "$1" "$2" "$PO_COLOR_RESET"
}

po_run_result() {
  local status=$1 duration="$PO_COLOR_DIM$PO_DOT ${M[duration]} ${2}s$PO_COLOR_RESET"
  # Some commands leave the cursor on their last output line.
  printf '\n'
  po_rule
  case "$status" in
    0) po_ok "${M[done]} $duration" ;;
    130) po_info "${M[cancelled]} $duration" ;;
    *) po_message FAIL "${3:-${M[failed]}} ($status) $duration" ;;
  esac
}

po_note_summary() { PO_SUMMARY+=("$1|$2|$3"); }
po_reset_summary() { PO_SUMMARY=(); }
po_print_summary() {
  local item status topic message
  po_section "${M[summary]}"
  if [[ -t 1 ]]; then po_rule; fi
  for item in "${PO_SUMMARY[@]}"; do
    IFS='|' read -r status topic message <<<"$item"
    printf '  '
    po_message "$status" "$PO_COLOR_BOLD$topic$PO_COLOR_RESET  $message"
  done
}

po_choice() { po_read_input "$1" menu "${M[select]} $PO_ARROW "; }
po_pause() {
  [[ -t 0 && -t 1 ]] || return 0
  local ignored
  printf '\n%s%s%s ' "$PO_COLOR_SECTION" "${1:-${M[pause]}}" "$PO_COLOR_RESET"
  po_read_input ignored pause '' || :
}

# A literal 0 remains valid as a field value. Use /0 to leave a form.
po_field() {
  local answer suffix=''
  [[ -z ${3:-} ]] || suffix=" [$3]"
  while po_read_input answer field "$2$suffix $PO_ARROW "; do
    [[ $answer != /0 ]] || return 1
    answer=${answer:-${3:-}}
    if [[ -n $answer || ${4:-} == optional ]]; then
      printf -v "$1" '%s' "$answer"
      return 0
    fi
    po_warn "${M[invalid]}"
  done
  return 1
}

po_answer_is() {
  local LC_ALL=C.UTF-8
  [[ ${1,,} == "$2" || ${1,,} == "${2:0:1}" ]]
}

po_ask_yes_no() {
  local response default=${2:-n} label="${M[no]}"
  if [[ $default == y ]]; then label=${M[yes]}; fi
  while IFS= read -r -p "$1 [${M[yes]^}/${M[no]^} $PO_DOT $label] " response; do
    if [[ -z $response ]]; then [[ $default == y ]]; return; fi
    po_answer_is "$response" "${M[yes]}" && return 0
    po_answer_is "$response" "${M[no]}" && return 1
    po_warn "${M[invalid]}"
  done
  return 1
}

po_confirm_action() {
  po_info "$1"
  [[ -z ${2:-} ]] || po_show_planned_command "${M[command]}" "$2"
  po_ask_yes_no "${M[run]}"
}

po_confirm_critical_action() {
  local reply
  po_warn "${M[critical]} $1"
  [[ -z ${2:-} ]] || po_show_planned_command "${M[command]}" "$2"
  [[ $PO_CONFIRM_FLAG != --no-confirms ]] || return 0
  IFS= read -r -p "${M[confirm]} $PO_ARROW " reply || return 1
  [[ $reply == CONFIRM ]]
}

po_command_exists() {
  local resolved
  resolved=$(command -v -- "$1" 2>/dev/null) || return 1
  # Bash can also report a non-executable file found in PATH.
  [[ $resolved == "$1" || ( -f $resolved && -x $resolved ) ]]
}
po_detect_distro() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    printf '%s\n' "${ID:-unknown}"
  else printf 'unknown\n'; fi
}
po_family() {
  case "$(po_detect_distro)" in
    debian|ubuntu) printf 'deb\n' ;;
    fedora|rhel|rocky|almalinux|centos) printf 'rpm\n' ;;
    *) printf 'unknown\n' ;;
  esac
}
po_warn_unsupported_distro() {
  [[ $(po_family) != unknown ]] || po_warn "${M[unsupported]} ($(po_detect_distro))"
}
po_admin_group() {
  case "$(po_family)" in deb) echo sudo ;; rpm) echo wheel ;; *) return 1 ;; esac
}
po_package_manager() {
  case "$(po_family)" in
    deb) po_command_exists apt-get && echo apt-get ;;
    rpm) if po_command_exists dnf5; then echo dnf5; elif po_command_exists dnf; then echo dnf; else return 1; fi ;;
    *) return 1 ;;
  esac
}
po_require_root_notice() {
  if ! po_is_root; then po_info "${M[authenticate]} $PO_DOT sudo"; fi
}
po_is_root() { (( EUID == 0 )); }
po_original_user() {
  if [[ -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then printf '%s\n' "$SUDO_USER"; else id -un; fi
}
po_sudo_status() {
  if po_is_root; then echo root
  elif ! po_command_exists sudo; then echo unavailable
  elif sudo -n true 2>/dev/null; then echo cached
  else echo authentication-required; fi
}
po_require_sudo() {
  po_is_root && return 0
  po_require_tools sudo || return 1
  sudo -n true 2>/dev/null && return 0
  po_info "${M[authenticate]} $PO_DOT ${1:-sudo}"
  sudo -v
}
po_run_as_root() {
  if po_is_root; then "$@"; else sudo -- "$@"; fi
}
po_validate_positive_integer() { [[ $1 =~ ^[1-9][0-9]*$ ]]; }
po_validate_username() { [[ $1 =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; }
po_validate_filename() { [[ -n $1 && $1 != [.-]* && $1 != */* && $1 != *[[:cntrl:]]* ]]; }
po_require_value() { [[ $# -ge 2 && -n $2 && $2 != --* ]] || { po_fail "${M[invalid]} ($1)"; return 2; }; }

po_show_planned_command() {
  printf '%s%s%s\n  %s%s%s\n' "$PO_COLOR_LABEL" "$1" "$PO_COLOR_RESET" "$PO_COLOR_BOLD" "$2" "$PO_COLOR_RESET"
}

source "$PO_LIB/dependencies.sh"
