Name: penguinops
Version: %{po_version}
Release: 1
Summary: Terminal toolkit for Linux server administration
License: GPL-3.0-or-later
URL: https://github.com/TitanniOpen/PenguinOps
BuildArch: noarch
Requires: bash >= 5, coreutils, findutils, grep, sed, gawk

%description
Review diagnostics, back up data and manage access, containers and
certificates from an interactive Bash menu or individual scripts.

%install
mkdir -p "%{buildroot}"
cp -a "%{_topdir}/../native/usr" "%{buildroot}/"

%files
%{_bindir}/penguinops
%{_datadir}/penguinops
