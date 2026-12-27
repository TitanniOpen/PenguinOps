#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Split before applying color so escape sequences never count as display cells.
po_menu_wrap() {
  local LC_ALL=C.UTF-8 text=$1 limit=$2 part
  local -n wrapped=$3
  wrapped=()
  (( limit > 1 )) || limit=2
  po_menu_measure "$text"
  while (( PO_CELLS > limit )); do
    part=${text:0:limit}
    po_menu_measure "$part"
    while (( PO_CELLS > limit )); do part=${part%?}; po_menu_measure "$part"; done
    if [[ $part == *' '* && ${text:${#part}:1} != ' ' ]]; then part=${part% *}; fi
    [[ -n $part ]] || part=${text:0:1}
    wrapped+=("$part")
    text=${text:${#part}}
    text=${text# }
    po_menu_measure "$text"
  done
  wrapped+=("$text")
}

# Keep continuation lines clear of the number column.
po_menu_text() {
  local indent=${2:-0} i
  local -a lines
  po_menu_wrap "$1" "$((PO_WIDTH-indent))" lines
  for i in "${!lines[@]}"; do
    if (( i )); then po_menu_line; printf '%*s' "$indent" ''; fi
    printf '%s' "${lines[i]}"
  done
}

PO_HEADER_ROWS=0
po_menu_title() {
  PO_HEADER_ROWS=0
  po_width
  printf '\n%s' "$PO_COLOR_SECTION"
  po_menu_text "PenguinOps $PO_ARROW $1${PO_CONFIRM_FLAG:+ [$PO_CONFIRM_FLAG]}"
  printf '%s\n' "$PO_COLOR_RESET"
  po_menu_begin
}

po_header_end_line() {
  printf '%*s%s%s%s\n' "$((inner-used+1))" '' "$PO_HEADER_BORDER" "$side" "$PO_COLOR_RESET"
  PO_HEADER_ROWS=$((PO_HEADER_ROWS+1))
  used=0
}

# Keep each level together when it fits, including the active label's padding.
po_header_piece() {
  local color=$1 text=$2 padding=${3:-0} line gap
  local -a lines
  po_menu_wrap "$text" "$((inner-2*padding))" lines
  for line in "${lines[@]}"; do
    po_menu_measure "$line"
    if (( used && used+1+PO_CELLS+padding > inner )); then po_header_end_line; fi
    gap=1
    if (( !used )); then
      printf '%s%s%s ' "$PO_HEADER_BORDER" "$side" "$PO_COLOR_RESET"
      gap=$padding
    fi
    printf '%s%*s%s%*s%s' "$color" "$gap" '' "$line" "$padding" '' "$PO_COLOR_RESET"
    used=$((used+gap+PO_CELLS+padding))
  done
}

po_header_level() {
  local padding=${3:-0}
  po_menu_measure "$2"
  # Move the separator with its label when they fit together on a fresh line.
  if (( used+3+PO_CELLS+padding > inner && 2+PO_CELLS+padding <= inner )); then
    po_header_end_line
  fi
  po_header_piece "$PO_HEADER_ACCENT" "$PO_ARROW"
  po_header_piece "$1" "$2" "$padding"
}

po_header_frame() {
  local current=$1 purpose=$2 meta=$3 parent inner=$((PO_WIDTH-4)) used=0
  local side='│' tl=╭ tr=╮ bl=╰ br=╯ rule
  shift 3
  if [[ $PO_SEP == - ]]; then side='|'; tl=+ tr=+ bl=+ br=+; fi
  printf -v rule '%*s' "$((PO_WIDTH-2))" ''
  rule=${rule// /$PO_SEP}
  PO_HEADER_ROWS=2
  printf '%s%s%s%s%s\n' "$PO_HEADER_BORDER" "$tl" "$rule" "$tr" "$PO_COLOR_RESET"
  po_header_piece "$PO_HEADER_ACCENT" PenguinOps
  for parent in "$@"; do po_header_level "$PO_HEADER_WHITE" "$parent"; done
  po_header_level "$PO_HEADER_ACTIVE" "$current" 1
  meta=${meta//[[:cntrl:]]/?}
  if [[ $meta == "$PO_ARROW "* ]]; then
    po_header_level "$PO_HEADER_WHITE" "${meta#* }"
  elif [[ -n $meta ]]; then po_header_piece "$PO_HEADER_WHITE" "$meta"; fi
  if [[ -n $PO_CONFIRM_FLAG || ( ${PO_MENU_CHILD:-} == 1 && ${PO_MENU_NOTICE:-} == --no-confirms ) ]]; then
    po_header_piece "$PO_HEADER_WHITE" '[--no-confirms]'
  fi
  po_header_end_line
  po_header_piece "$PO_HEADER_HINT" "$purpose"
  po_header_end_line
  printf '%s%s%s%s%s\n' "$PO_HEADER_BORDER" "$bl" "$rule" "$br" "$PO_COLOR_RESET"
}

# Current screen, purpose, optional metadata and parent levels in display order.
po_menu_header() {
  local current=$1 purpose=$2 meta=${3:-} parent path=''
  po_width
  if [[ -t 1 && ${PO_PLAIN_TITLES:-0} != 1 ]] && (( PO_WIDTH >= 8 )); then
    po_header_frame "$current" "$purpose" "$meta" "${@:4}"
    po_menu_begin
  else
    for parent in "${@:4}"; do path+="$parent $PO_ARROW "; done
    po_menu_title "$path$current${meta:+ $meta}"
  fi
}

po_menu_heading() {
  local LC_ALL=C.UTF-8 title=${M[$1]} items=${2:-13}
  if (( PO_WIDTH >= 64 && PO_HEIGHT >= 24 && (items <= 8 || PO_HEIGHT >= 24+PO_HEADER_ROWS) )); then
    po_menu_line
  fi
  printf '%s%s%s' "$PO_COLOR_LABEL" "${title^^}" "$PO_COLOR_RESET"
  po_menu_line
}

po_menu_hint() {
  printf '%s' "$PO_COLOR_DIM"
  po_menu_text "$1"
  printf '%s' "$PO_COLOR_RESET"
  po_menu_line
}

# Wrap descriptions at the terminal width, leaving the command itself copyable.
po_render_command_detail() {
  local privilege=$PO_COLOR_LABEL effect=$PO_COLOR_LABEL gap='   ' field value
  if [[ $6 == sudo ]]; then privilege=$PO_COLOR_WARN; fi
  if [[ $7 == change ]]; then effect=$PO_COLOR_WARN; fi
  if [[ -t 1 ]]; then
    po_width
    printf '\n%s' "$PO_COLOR_SECTION"
    po_menu_text "[$1] $2"
    printf '%s\n' "$PO_COLOR_RESET"
    po_menu_measure "  ${M[privilege]}  ${M[$6]}   ${M[effect]}  ${M[tag_$7]}"
    if (( PO_CELLS > PO_WIDTH )); then gap=$'\n  '; fi
  else po_section "[$1] $2"; fi
  for field in group purpose; do
    if [[ $field == group ]]; then value=$3; else value=$4; fi
    printf '  %s%s%s  ' "$PO_COLOR_DIM" "${M[$field]}" "$PO_COLOR_RESET"
    if [[ -t 1 ]]; then
      po_menu_measure "${M[$field]}"
      po_menu_text "$value" "$((PO_CELLS+4))"
    else printf '%s' "$value"; fi
    printf '\n'
  done
  printf '  %s  %s%s%s  %s\n' "${M[privilege]}" "$privilege${M[$6]}$PO_COLOR_RESET" "$gap" \
    "${M[effect]}" "$effect${M[tag_$7]}$PO_COLOR_RESET"
  po_show_planned_command "${M[command]}" "$5"
}

# Tags are separate from labels so that narrow displays never hide an impact.
po_menu_row() {
  local number=$1 title=$2 tags=${3:-} hint=${4:-} tag badges='' color=$PO_COLOR_LABEL
  local left gap indent=5 badge_indent=5
  if (( ${#number} > 2 )); then indent=$((3+${#number})); fi
  po_menu_record "$number" 0 "$title"
  printf ' %s%2s%s  ' "$PO_COLOR_NUMBER" "$number" "$PO_COLOR_RESET"
  po_menu_text "$title" "$indent"
  left=$((indent+PO_CELLS))
  for tag in $tags; do
    badges+="${badges:+ }[${M[tag_$tag]}]"
    case "$tag" in change|delete|sudo|unavailable) color=$PO_COLOR_WARN ;; esac
  done
  if [[ -n $badges ]]; then
    po_menu_measure "$badges"
    gap=$((PO_WIDTH-PO_CELLS-left))
    if (( gap < 1 )); then
      po_menu_line
      # Borrow the number column before wrapping a long group of badges.
      if (( PO_CELLS <= PO_WIDTH && PO_CELLS+5 > PO_WIDTH )); then badge_indent=$((PO_WIDTH-PO_CELLS)); fi
      printf '%*s' "$badge_indent" ''
    else printf '%*s' "$gap" ''; fi
    printf '%s' "$color"
    po_menu_text "$badges" "$badge_indent"
    printf '%s' "$PO_COLOR_RESET"
  fi
  if [[ -n $hint ]] && (( PO_WIDTH >= 64 && PO_HEIGHT >= 22 )); then
    po_menu_measure "$hint"
    gap=$((34-left))
    if (( gap < 2 )); then gap=2; fi
    if [[ ${5:-} == inline ]] && (( left+gap+PO_CELLS <= PO_WIDTH )); then
      printf '%*s%s%s%s' "$gap" '' "$PO_COLOR_DIM" "$hint" "$PO_COLOR_RESET"
    elif [[ ${5:-} != inline ]]; then
      po_menu_line
      printf '     %s' "$PO_COLOR_DIM"
      po_menu_text "$hint" 5
      printf '%s' "$PO_COLOR_RESET"
    fi
  fi
  po_menu_line
}

po_menu_back() { po_menu_row 0 "${M[back]}"; }

# Allow room for group labels, wrapped badges, the footer and the input line.
po_menu_group_page() {
  local available=$((PO_HEIGHT-PO_HEADER_ROWS))
  if (( PO_WIDTH < 64 )); then page=$(( (available-4)/2 ))
  else page=$((available-7)); fi
  if (( page < 1 )); then page=1; fi
  if (( page > $1 )); then page=$1; fi
}

# A typed number can open a different page. Keep that row visible on return.
po_menu_resume() {
  local page_size=$1 count=$2
  if [[ ${choice:-} =~ ^[1-9][0-9]{0,8}$ ]] && (( choice <= count )) && po_interactive_keys; then
    offset=$((choice-1))
  fi
  offset=$((offset/page_size*page_size))
}

# Each caller keeps its own local choice and offset across nested menus.
po_menu_turn() {
  local page_size=$1 count=$2
  (( page_size < count )) || return 1
  case "${choice^^}" in
    "${M[key_next]}") if (( offset+page_size < count )); then offset=$((offset+page_size)); fi ;;
    "${M[key_previous]}") if (( offset > 0 )); then offset=$((offset-page_size)); fi ;;
    *) return 1 ;;
  esac
  choice=''
}

po_menu_keys() {
  local used=0 action key label
  for action in "$@"; do
    case $action in
      back|exit) key=0 ;;
      help) key='?' ;;
      search) key=/ ;;
      mark_favorite)
        action=favorites
        key="${M[key_favorites]} 1"
        if po_interactive_keys; then key="${M[key_favorites]} #"; fi ;;
      *) key=${M[key_$action]} ;;
    esac
    label=${M[$action]}
    po_menu_measure "[$key] $label"
    if (( used && used+3+PO_CELLS > PO_WIDTH )); then po_menu_line; used=0; fi
    if (( used )); then printf '   '; used=$((used+3)); fi
    po_menu_record "$key" "$((used+1))" "$label"
    printf '%s[%s]%s %s' "$PO_COLOR_NUMBER" "$key" "$PO_COLOR_RESET" "$label"
    used=$((used+PO_CELLS))
  done
  po_menu_line
}

# Keep the value separate from the escaped label shown for paths and container names.
po_pick_item() {
  local -n options=$2
  local choice offset=0 total=${#options[@]} page i width rows=1
  local -a labels=()
  po_width
  page=$total
  width=$((PO_WIDTH-4-${#total}))
  if (( width < 2 )); then width=2; fi
  for i in "${!options[@]}"; do
    printf -v 'labels[i]' '%q' "${options[i]}"
    po_menu_measure "${labels[i]}"
    if (( PO_CELLS > rows*width )); then rows=$(( (PO_CELLS+width-1)/width )); fi
  done
  while true; do
    if [[ ${PO_MENU_CHILD:-} == 1 && $# -gt 2 && -t 1 ]]; then
      po_menu_header "${@:3}"
    else po_menu_begin; fi
    if po_interactive_keys; then
      page=$(( (PO_HEIGHT-PO_HEADER_ROWS-5)/rows ))
      if (( page < 1 )); then page=1; fi
    fi
    for ((i=offset; i<total && i<offset+page; i++)); do
      po_menu_row "$((i+1))" "${labels[i]}"
    done
    if (( page < total )); then po_menu_keys previous next back
    else po_menu_back; fi
    po_choice choice || return 1
    if po_menu_turn "$page" "$total"; then continue; fi
    if [[ $choice == 0 ]]; then
      if [[ ${PO_MENU_CHILD:-} == 1 && -t 0 && -t 1 ]]; then return 125; fi
      printf -v "$1" '%s' ''
      return 0
    fi
    if [[ $choice =~ ^[1-9][0-9]{0,8}$ ]] && (( choice <= total )); then
      printf -v "$1" '%s' "${options[choice-1]}"
      return 0
    fi
    po_warn "${M[invalid]}"
  done
}
