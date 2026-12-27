# Installation and updates

## Install from GitHub Releases

Download the [package for your distribution](https://github.com/TitanniOpen/PenguinOps/releases) and its `SHA256SUMS`. In the download folder, run `sha256sum --check --ignore-missing SHA256SUMS`. Confirm the selected file reports `OK`. Replace `1.0.0` with your release version.

| Format | Install | Remove |
| --- | --- | --- |
| Debian / Ubuntu | `sudo apt install ./penguinops_1.0.0_all.deb` | `sudo apt remove penguinops` |
| Fedora / RHEL / Rocky Linux / AlmaLinux | `sudo dnf install ./penguinops-1.0.0.noarch.rpm` | `sudo dnf remove penguinops` |

Use `penguinops` from any directory as a regular user, including over SSH. The command in `/usr/bin` starts the menu in `/usr/share/penguinops`. For a different language, try `penguinops --lang pt-BR`. Run `penguinops --help` to see the available options.

## Portable archive or source checkout

Use `tar -xzf penguinops-1.0.0.tar.gz` in a directory you control, then `cd penguinops-1.0.0` and run `./penguinops`. Keep the full directory tree together. The following commands work from the extracted directory, a source checkout or `/usr/share/penguinops`.

```bash
bash checks/selfcheck.sh --verbose
./penguinops --help
bash bin/po-server.sh --module incident
```

To use `penguinops` from another directory with a portable copy, run `export PATH="$PWD:$PATH"` at the project root for that session. Add `$PWD/bin` separately if you need the original launcher names. Avoid a writable shared checkout when using sudo.

## Dependencies

| Feature | Commands or services |
| --- | --- |
| Menu and diagnostics | Bash 5, GNU coreutils, awk, grep, sed and the commands shown in the selected entry |
| Backups | GNU find, tar, gzip, stat, realpath, a writable destination with hard-link support |
| Security changes | sudo or root, systemd, systemd-run, flock, timeout, applicable service tools, restorecon when SELinux is enabled |
| UFW review and recovery | ufw, iptables-save, ip6tables-save, jq for nftables checks |
| firewalld review and recovery | firewall-cmd, an active zone, sshd |
| Keys and certificates | ssh-keygen, OpenSSL and optionally Certbot |
| Container diagnostics | Docker CLI or Podman for the selected runtime, plus the Docker Compose plugin for Compose projects |
| Docker updates | Docker CLI and local daemon, jq, curl, flock, sha256sum |
| Isolated tests | Python 3, jq, curl, flock, OpenSSL, ssh-keygen and GNU utilities |

## Installing missing dependencies

Selecting an unavailable action in a terminal menu shows the missing tools and checks local APT or DNF metadata. Review the proposed package list before confirming. Packages may start services. The package manager may ask for confirmation again. If no matching package is found, check the local cache and enabled repositories or install the tool manually. PenguinOps does not add repositories. Without sudo, ask an administrator to run the displayed command as root.

When the Docker CLI is missing, the local proposal includes the engine if needed. A remote target needs only a client. If the context cannot be resolved without the CLI, install the client first, then review a separate engine proposal for a local context. Only Compose actions require the plugin. File-based volume backups can still run without Docker. A detected command does not guarantee access to a daemon, service, file or device.

## Updating and removing PenguinOps

For a DEB or RPM upgrade, verify the new download and repeat the install command with its new filename. Installing a release file does not configure an APT or DNF repository. Finish pending recovery operations before changing the installation. Package removal leaves external state and user data in place.

For updates, review the changes and migration notes, keep configuration and state outside the checkout, then update your clean Git checkout with `git pull --ff-only` or replace the extracted copy. Rerun the toolkit check. Removal means removing any shell references and scheduled commands you added and retiring the checkout after verifying that no recovery operation is pending. Preserve backups and persistent state.
