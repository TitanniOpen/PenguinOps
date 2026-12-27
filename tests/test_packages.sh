#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run from the project root. An optional second directory supplies an older package.
set -euo pipefail
image=${1:?expected a test image}
case "$image" in
  debian:*|ubuntu:*) suffix=deb ;;
  fedora:*|rockylinux/rockylinux:*) suffix=rpm ;;
  *) exit 2 ;;
esac
id=$(docker run --rm -d "$image" sleep 1800)
trap 'docker rm -f "$id" >/dev/null' EXIT
install_package() {
  local files=("$1"/*."$suffix")
  [[ ${#files[@]} == 1 && -f ${files[0]} ]]
  docker cp "${files[0]}" "$id:/tmp/penguinops.$suffix"
  if [[ $suffix == deb ]]; then
    docker exec "$id" apt-get install -y /tmp/penguinops.deb
  else
    docker exec "$id" dnf -y --disablerepo='*' install /tmp/penguinops.rpm
  fi
}
if [[ -n ${2:-} ]]; then install_package "$2"; fi
install_package dist
docker exec -i -u nobody -w /tmp "$id" bash -s -- "$(<VERSION)" <<'BASH'
set -euo pipefail
trap 'echo "Package check failed at $LINENO: $BASH_COMMAND" >&2' ERR
export NO_COLOR=1 PO_LANG=en-US HOME=/tmp
root=/usr/share/penguinops
[[ $(command -v penguinops) -ef /usr/bin/penguinops && $(<"$root/VERSION") == "$1" ]]
[[ ! -w $root && -x $root/penguinops ]]
[[ $(penguinops --help) == *'penguinops [--lang'* ]]
[[ $(penguinops --lang pt-BR <<<0) == *Segurança* ]]
[[ $(penguinops --overview) == *CPU* ]]
[[ $(penguinops --search ssh <<<0) == *SSH* ]]
check=$(bash "$root/checks/selfcheck.sh")
[[ $check == *'FAIL 0'* && $check != *'outside PATH'* ]]
BASH
if [[ $suffix == deb ]]; then docker exec "$id" apt-get remove -y penguinops
else docker exec "$id" dnf -y --disablerepo='*' remove penguinops; fi
docker exec "$id" bash -c '[[ ! -e /usr/share/penguinops && ! -L /usr/bin/penguinops && ! -e /usr/bin/penguinops ]]'
printf 'Package tests OK on %s\n' "$image"
