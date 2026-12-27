#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
pyenv_bin="$PO_AUTORUN_HOME/.pyenv/bin"
if [[ -x $pyenv_bin/pyenv && -O $pyenv_bin/pyenv ]]; then
  if [[ :$PATH: != *":$pyenv_bin:"* ]]; then export PATH="$pyenv_bin:$PATH"; fi
  eval "$("$pyenv_bin/pyenv" init --path)"
  if "$pyenv_bin/pyenv" commands 2>/dev/null | grep -qx virtualenv-init; then
    eval "$("$pyenv_bin/pyenv" virtualenv-init -)"
  fi
fi
