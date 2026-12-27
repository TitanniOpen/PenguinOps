#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
if command -v eza >/dev/null; then
  alias ll='eza -lah --group-directories-first --color=auto'
else
  alias ll='ls -lah --group-directories-first --color=auto'
fi
if command -v ss >/dev/null; then alias ss4='ss -ln4'; fi
