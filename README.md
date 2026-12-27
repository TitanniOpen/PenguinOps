<p align="center">
  <img src="assets/penguinops.svg" alt="Penguin with a terminal prompt" width="116">
</p>

<h1 align="center">PenguinOps</h1>

<p align="center"><strong>Your servers. Your terminal. Your control.</strong></p>

<p align="center">
  <a href="LICENSE"><img alt="GPL 3.0 or later" src="https://img.shields.io/badge/license-GPL--3.0--or--later-24558f"></a>
  <a href="https://github.com/TitanniOpen/PenguinOps/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/TitanniOpen/PenguinOps?label=release&amp;color=2563eb"></a>
  <a href="https://github.com/TitanniOpen/PenguinOps/actions/workflows/ci.yml"><img alt="Checks" src="https://github.com/TitanniOpen/PenguinOps/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="GNU/Linux" src="https://img.shields.io/badge/platform-GNU%2FLinux-155e75">
  <img alt="Bash 5+" src="https://img.shields.io/badge/Bash-5%2B-167456">
</p>

PenguinOps brings Linux server diagnostics, backups and access management into one Bash menu. Open it locally or over SSH, search for a task and review the command before running it. Individual scripts are available for automation.

**[Download](https://github.com/TitanniOpen/PenguinOps/releases)** · [Get started](#get-started) · [User guide](docs/usage.md) · [Contribute](CONTRIBUTING.md)

[English](docs/en-US.md) · [Português](docs/pt-BR.md) · [Español](docs/es.md) · [Deutsch](docs/de.md) · [Français](docs/fr.md) · [Italiano](docs/it.md) · [简体中文](docs/zh-CN.md)

![PenguinOps terminal showing resource usage, the six administration areas and keyboard shortcuts](assets/screenshots/overview.png)

*The interactive menu with fictional server and account data.*

## What you can do

- **[Diagnose a server](checks/server/README.md).** Browse 196 commands in 11 modules, from incident triage and logs to network, disk and database checks.
- **[Manage access](docs/hardening.md).** Review SSH, sudo, firewall rules, updates and Fail2ban. Test a second login before keeping SSH or firewall changes.
- **[Back up data](tools/backup/README.md).** Archive directories, server configuration and Docker volumes. Preview retention before deleting anything.
- **[Manage containers](tools/docker/README.md).** Inspect Docker and Podman, simulate image updates and check the health of replacement containers.
- **[Manage certificates](tools/certificates/README.md).** Review Certbot services, issue client certificates and generate [SSH keys](tools/ssh/README.md).
- **[Set up a shell](tools/linux/README.md).** Preview Bash profiles, aliases and startup scripts.

## Get started

Download one package and `SHA256SUMS` from [GitHub Releases](https://github.com/TitanniOpen/PenguinOps/releases). In the download directory, run `sha256sum --check --ignore-missing SHA256SUMS` and confirm that your file reports `OK`. The commands below use the [first release, 1.0.0](docs/releases/1.0.0.md). For later releases, use the version you downloaded.

| System | Install or extract | Launch |
| --- | --- | --- |
| Debian, Ubuntu | `sudo apt install ./penguinops_1.0.0_all.deb` | `penguinops` |
| Fedora, RHEL, Rocky Linux, AlmaLinux | `sudo dnf install ./penguinops-1.0.0.noarch.rpm` | `penguinops` |
| Portable GNU/Linux | `tar -xzf penguinops-1.0.0.tar.gz` | `./penguinops-1.0.0/penguinops` |

Use Bash 5 or later and a regular account. The menu shows which actions need extra tools or elevated privileges. See [installation, updates and removal](install/README.md).

```bash
penguinops --overview
penguinops --search ssh
penguinops --lang pt-BR
penguinops --help
```

From a source checkout, run `bash checks/selfcheck.sh` and `./penguinops`. Use the arrow keys and `Enter` to navigate, `/` to search, `?` for help and `0` to go back.

## Before changing a server

Diagnostics list commands by default. Some checks can reveal sensitive data. Review [confirmation levels](docs/usage.md#confirmations) before using automation. Keep an independent console available when changing remote access and read the [recovery guide](docs/hardening.md).

## Learn more

[All guides](docs/README.md) · [Configuration](config/README.md) · [Migration notes](docs/usage.md#tools-and-migration) · [Report a security issue](SECURITY.md) · [Release process](docs/releases/README.md)

Contributions to the scripts, tests, documentation and translations are welcome. See [how to contribute](CONTRIBUTING.md).

## License

PenguinOps is free software under the [GNU General Public License, version 3 or later](LICENSE). It is distributed without warranty.
