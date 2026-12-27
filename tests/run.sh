#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
export PO_LANG=en-US NO_COLOR=1

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash -n "$PROJECT_ROOT/penguinops"
while IFS= read -r script; do
  bash -n "${script}"
done < <(find "${PROJECT_ROOT}" -type f -name '*.sh' | sort)

bash "${PROJECT_ROOT}/tests/test_common.sh"
bash "${PROJECT_ROOT}/tests/test_server_catalog.sh"
bash "${PROJECT_ROOT}/tests/test_dependencies.sh"
bash "${PROJECT_ROOT}/tests/test_sudo_rules.sh"
python3 "${PROJECT_ROOT}/tests/test_docker.py"
python3 "${PROJECT_ROOT}/tests/test_security.py"
python3 "${PROJECT_ROOT}/tests/test_suite.py"
python3 "${PROJECT_ROOT}/tests/test_keyboard.py"
python3 -B "${PROJECT_ROOT}/tests/test_release.py"

printf 'All tests passed.\n'
