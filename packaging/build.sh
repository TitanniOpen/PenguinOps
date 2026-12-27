#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build all three distributions from the same committed files.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
version=$(git show HEAD:VERSION)
[[ $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || exit 1
epoch=$(git show -s --format=%ct HEAD)
export SOURCE_DATE_EPOCH=$epoch
out=$PWD/dist
if [[ -e $out ]]; then echo 'Move the existing dist directory before building.' >&2; exit 1; fi
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage/out"
name=penguinops-$version
mkdir "$stage/$name"
git archive HEAD -- VERSION LICENSE README.md CONTRIBUTING.md SECURITY.md penguinops \
  'bin/*.sh' 'checks/*.sh' 'lib/*.sh' 'tools/*.sh' 'locales/*.tsv' \
  'bin/*.md' 'checks/*.md' 'tools/*.md' 'config/*.md' 'docs/*.md' 'install/*.md' 'lib/*.md' \
  'assets/*.png' 'assets/*.svg' | tar -x -C "$stage/$name"
chmod 755 "$stage/$name"/{penguinops,bin/po-*.sh}
tar -C "$stage" --sort=name --mtime="@$epoch" --owner=0 --group=0 --numeric-owner \
  -cf - "$name" | gzip -n >"$stage/out/$name.tar.gz"

root=$stage/native
mkdir -p "$root"/usr/{bin,share} "$root/DEBIAN"
mv "$stage/$name" "$root/usr/share/penguinops"
ln -s ../share/penguinops/penguinops "$root/usr/bin/penguinops"
{ printf 'Version: %s\n' "$version"; git show HEAD:packaging/control; } >"$root/DEBIAN/control"
dpkg-deb --root-owner-group --build "$root" "$stage/out/penguinops_${version}_all.deb"

git show HEAD:packaging/penguinops.spec >"$stage/penguinops.spec"
rpmbuild -bb --define "_topdir $stage/rpm" --define "po_version $version" \
  --define "_tmppath $stage" --define "_dbpath $stage/db" \
  --define "use_source_date_epoch_as_buildtime 1" --define "build_mtime_policy clamp_to_source_date_epoch" \
  --define "_buildhost penguinops" \
  "$stage/penguinops.spec"
mv "$stage/rpm/RPMS/noarch/$name-1.noarch.rpm" "$stage/out/$name.noarch.rpm"

(
  cd "$stage/out"
  sha256sum penguinops*.deb penguinops*.rpm penguinops*.tar.gz >SHA256SUMS
  sha256sum --check SHA256SUMS
)
mkdir "$out"
mv "$stage/out/"* "$out/"
