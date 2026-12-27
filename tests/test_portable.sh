#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(<VERSION)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export PO_LANG=en-US NO_COLOR=1
(cd dist && sha256sum --check SHA256SUMS)
mkdir "$tmp/portable copy"
tar -xzf "dist/penguinops-$version.tar.gz" -C "$tmp/portable copy"
root="$tmp/portable copy/penguinops-$version"
cd "$tmp"
[[ $(<"$root/VERSION") == "$version" && -f $root/LICENSE && -x $root/penguinops ]]
[[ ! -e $root/.git && ! -e $root/.github && ! -e $root/tests && ! -e $root/packaging ]]
[[ -z $(find "$root" \( -type l -o -perm /022 -o -name '*.pem' -o -name '*.key' -o -name '.env*' -o -name '*.log' \) -print) ]]
[[ $("$root/penguinops" --help) == *'penguinops [--lang'* ]]
[[ $("$root/penguinops" --lang pt-BR <<<0) == *Segurança* ]]
[[ $("$root/penguinops" --overview) == *CPU* ]]
[[ $("$root/penguinops" --search ssh <<<0) == *SSH* ]]
mkdir source
touch 'source/test file.txt'
menu=$("$root/penguinops" <<EOF
3
1
$tmp/source
$tmp
demo
*.txt
0
0
EOF
)
printf -v script '%q' "$root/tools/backup/backup_generico.sh"
[[ $menu == *"$script"* && $(tar -tzf ./*_penguinops_demo.tar.gz) == 'test file.txt' ]]
bash "$root/checks/selfcheck.sh"
printf 'Portable package OK\n'
