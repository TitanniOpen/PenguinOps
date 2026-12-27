#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
if [[ -n ${PO_AUTORUN_SCRIPTS_ROOT:-} && -d $PO_AUTORUN_SCRIPTS_ROOT ]]; then
  while IFS= read -r -d '' subdir; do
    if [[ $subdir != *:* && :$PATH: != *":$subdir:"* ]]; then export PATH="$PATH:$subdir"; fi
  done < <(find "$(realpath -e -- "$PO_AUTORUN_SCRIPTS_ROOT")" -type d -print0 | sort -z)
fi
