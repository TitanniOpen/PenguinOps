#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

# Count wide characters in labels and paths, independently of the selected language.
po_menu_measure() {
  local LC_ALL=C.UTF-8
  local wide=${1//[!一-鿿㐀-䶿　-〿！-～ぁ-ヿ가-힣]/}
  PO_CELLS=$((${#1}+${#wide}))
}

po_interactive_keys() {
  [[ -t 0 && -t 1 && ${TERM:-dumb} != dumb && $TERM != unknown ]]
}

# All coordinates are relative to the input line, including wrapped rows.
po_menu_begin() {
  PO_MENU_LINE=0
  PO_KEYS=() PO_ROWS=() PO_COLS=() PO_LABELS=()
}
po_menu_begin

po_menu_line() {
  printf '\n'
  PO_MENU_LINE=$((PO_MENU_LINE+1))
}

po_menu_record() {
  po_interactive_keys || return 0
  PO_KEYS+=("$1")
  PO_ROWS+=("$PO_MENU_LINE")
  PO_COLS+=("$2")
  PO_LABELS+=("$3")
}

# Save and restore the prompt cursor. Only the old and new targets are repainted.
po_menu_mark() {
  local pos=$1 active=$2 col=${PO_COLS[$1]} token=${PO_KEYS[$1]} label=${PO_LABELS[$1]}
  local up=$((PO_MENU_LINE-PO_ROWS[pos])) normal marked color=''
  if (( PO_MENU_LINE-PO_ROWS[0] >= PO_HEIGHT )); then
    # On very short screens keep the selected item just above the prompt.
    (( active )) || return 0
    up=1 col=1
    marked=$'\033[K'"$PO_ARROW $token  "
    local limit=$((PO_WIDTH-${#token}-4))
    if (( limit < 1 )); then limit=1; fi
    label=${label:0:limit}
    po_menu_measure "$label"
    while (( PO_CELLS > limit )); do label=${label%?}; po_menu_measure "$label"; done
  elif (( col == 0 )); then
    col=1
    printf -v token '%2s' "$token"
    normal=" $PO_COLOR_NUMBER$token$PO_COLOR_RESET"
    marked="$PO_ARROW$token"
    po_menu_measure "$label"
    if (( PO_CELLS+${#token}+3 <= PO_WIDTH )); then label="  $label"; else label=''; fi
  else
    normal="${PO_COLOR_NUMBER}[$token]$PO_COLOR_RESET"
    marked=">$token<"
    label=" $label"
  fi
  if (( active )); then
    if [[ -n $PO_COLOR_RESET ]]; then color=$'\033[1;7m'; fi
    normal="$color$marked"
  fi
  printf '\0337\033[%dA\033[%dG%s%s%s\0338' "$up" "$col" "$normal" "$label" "$PO_COLOR_RESET"
}

# Bash restores the terminal after each read. Only an escape sequence has a timeout.
po_read_key() {
  local part
  IFS= read -rsN1 PO_KEY || return 1
  case "$PO_KEY" in
    $'\004') return 1 ;;
    $'\177'|$'\b') PO_KEY=erase ;;
    $'\r'|$'\n') PO_KEY=enter ;;
    $'\033')
      PO_KEY=''
      IFS= read -rsN1 -t 0.2 part || return 0
      [[ $part == '[' || $part == O ]] || return 0
      while IFS= read -rsN1 -t 0.2 part; do
        case "$part" in
          A) PO_KEY=up; break ;;
          B) PO_KEY=down; break ;;
          [0-9]|\;|\?) continue ;;
          *) break ;;
        esac
      done ;;
    [[:cntrl:]]) PO_KEY='' ;;
  esac
}

po_read_input() {
  local kind=$2 prompt=$3
  if ! po_interactive_keys; then
    IFS= read -r -p "$prompt" "$1"
    return
  fi
  local LC_ALL=C.UTF-8 buffer='' visible previous pos=0 i count=0 last='' start limit
  if [[ $kind == menu ]]; then
    count=${#PO_KEYS[@]}
    (( count )) || return 1
    previous=${!1:-}
    for i in "${!PO_KEYS[@]}"; do
      if [[ ${PO_KEYS[i],,} == "${previous,,}" ]]; then pos=$i; break; fi
    done
    last=${PO_KEYS[0]}
    if [[ ${PO_KEYS[pos]} =~ ^[1-9] ]]; then last=${PO_KEYS[pos]}; fi
    prompt="↑↓ ${M[navigate]} $PO_ARROW "
    po_menu_measure "$prompt"
    if (( PO_CELLS+6 >= PO_WIDTH )); then prompt="↑↓ Enter  ${M[select]} $PO_ARROW "; fi
    if (( PO_MENU_LINE-PO_ROWS[0] >= PO_HEIGHT )); then printf '\n'; fi
    po_menu_mark "$pos" 1
  else po_width; fi
  po_menu_measure "$prompt"
  if (( PO_CELLS+4 >= PO_WIDTH )); then
    if [[ $kind == menu ]]; then prompt="↑↓ Enter $PO_ARROW "
    else printf '%s\n' "$prompt"; prompt="$PO_ARROW "; fi
    po_menu_measure "$prompt"
  fi
  start=$((PO_CELLS+1))
  limit=$((PO_WIDTH-start))
  if (( limit < 2 )); then limit=2; fi
  printf '%s' "$prompt"
  while po_read_key; do
    case "$PO_KEY" in
      enter)
        if [[ $kind == menu && -z $buffer ]]; then
          buffer=${PO_KEYS[pos]}
          if [[ $buffer == "${M[key_favorites]} #" ]]; then buffer="${M[key_favorites]} $last"; fi
        fi
        printf '\n'
        printf -v "$1" '%s' "$buffer"
        return 0 ;;
      erase)
        if [[ -z $buffer ]]; then
          printf '\n'
          [[ $kind != field ]] || return 1
          printf -v "$1" '%s' 0
          return 0
        fi
        buffer=${buffer%?} ;;
      up|down)
        [[ $kind == menu && -z $buffer ]] || continue
        po_menu_mark "$pos" 0
        if [[ $PO_KEY == up ]]; then pos=$(((pos+count-1)%count))
        else pos=$(((pos+1)%count)); fi
        if [[ ${PO_KEYS[pos]} =~ ^[1-9] ]]; then last=${PO_KEYS[pos]}; fi
        po_menu_mark "$pos" 1
        continue ;;
      '') continue ;;
      *)
        [[ $kind != pause ]] || continue
        buffer+=$PO_KEY
        if (( ${#buffer} <= limit )); then
          po_menu_measure "$buffer"
          if (( PO_CELLS <= limit )); then printf '%s' "$PO_KEY"; continue; fi
        fi ;;
    esac
    # A long typed selection must not scroll the menu out of place.
    visible=${buffer: -limit}
    if (( ${#buffer} < limit )); then visible=$buffer; fi
    po_menu_measure "$visible"
    while (( PO_CELLS > limit )); do visible=${visible:1}; po_menu_measure "$visible"; done
    printf '\033[%dG\033[K%s' "$start" "$visible"
  done
  printf '\n'
  return 1
}
