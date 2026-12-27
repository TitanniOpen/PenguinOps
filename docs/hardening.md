# Security review and recovery

```bash
bash checks/security.sh --menu
bash checks/security.sh --module sshd
bash checks/security.sh --all
bash checks/security.sh --onboarding
```

Run on the host being reviewed. Inside a container, users, ports, firewall state and services can differ. A full review is interactive and offers follow-up actions. Decline change prompts for an audit. Individual modules are `sshd`, `sudo`, `firewall`, `fail2ban`, `packages`, `updates`, `docker` and `selfcheck`. Guided setup visits administrator access, SSH, the firewall, Fail2ban, updates and Docker. Each stage can be skipped.

Rechecking an area replaces that area's findings. The session summary distinguishes attention, unknown, verified and inapplicable results. Missing permissions are an unknown result. The summary option exports a new private file and refuses overwrites. Inspect it before sharing. Log output, command lines, hostnames, mount paths and free-text exception reasons may be sensitive.

## Before applying changes

1. Keep a working administrative session open and arrange console access independent of SSH.
2. Select an existing non-root administrator or create a local account. Use `passwd` interactively. If it fails after account creation, finish configuration manually. Verify a single public key's fingerprint. Existing keys are retained. The helper installs the key as its owner and saves previous state under `/var/lib/penguinops/security`.
3. Verify the effective sudo policy. Membership in `sudo` or `wheel` alone does not guarantee access. Review `sudo -l`, check `visudo -c` and use a fresh login after changing groups. A narrowly named executable can still allow arbitrary actions through arguments. Keep managed rules restricted to trusted commands.
4. Test a second public-key login and `sudo -v`. The tool records your confirmation. It cannot verify the remote path on your behalf.

## Protected changes

Review the proposal. Authorizing a key, changing sudo privileges and applying SSH or firewall changes require `CONFIRM` by default. Pass `--no-confirms` to the hub or `checks/security.sh` to skip typing the word for that run. Local account creation, package operations and Fail2ban use yes/no questions with no as the default.

For SSH, firewall and Fail2ban changes, a privileged helper checks systemd and acquires a lock. It creates a private `/var/lib/penguinops/security/operation.*` directory containing snapshots, the proposal, recovery code and `RESTORE.txt`. The recovery timer must be armed before the operation can start.

- **SSH** validates a candidate with `sshd -t` and effective values with `sshd -T`. A managed include precedes the main configuration. Other connection contexts and `Match` blocks may differ. Review MFA requirements. Changes leave SSH ports and listen addresses alone.
- **UFW** inspects iptables and nftables, previews the proposed commands and blocks conflicting or unknown rules. Docker NAT and custom policies may require manual review. When enabling UFW, verify application ports as well as SSH. The tool refuses automatic deletion of an SSH port rule.
- **firewalld** requires an active zone. The helper snapshots the exact port or rich rule separately in runtime and permanent configuration. Only the runtime rule changes initially. Confirmation saves that specific rule after checking for conflicts. Rollback restores the recorded state without a general reload. The tool does not automatically switch on another firewall.
- **Fail2ban** configures the SSH jail for the detected ports using the systemd backend. It checks the configuration and jail before completing. Existing unmanaged files are protected. Package installation can start services separately.

For SSH and firewall changes, **test a new SSH connection and sudo again**. To keep the change, type `CONFIRM` a second time, or answer yes when using `--no-confirms`. The five-minute timer starts before application. EOF, a different answer or a timeout requests recovery. Leave the first session open. Timers are transient and cannot guarantee recovery across power loss or reboot.

If recovery fails, use the console, read the operation's `state` and `RESTORE.txt`, and inspect the saved files. Run the exact restore command provided there as root. Substitute the actual directory printed by the tool for `OPERATION` in this example.

```bash
sudo cat /var/lib/penguinops/security/OPERATION/RESTORE.txt
sudo bash /var/lib/penguinops/security/OPERATION/transaction.sh restore /var/lib/penguinops/security/OPERATION
```

Verify access, configuration and service status before proceeding. Restoring an old snapshot can supersede later edits. Never remove a pending operation directory to bypass the lock. Account, package, sudo and key operations are separate from timed recovery. A backup is not automatic rollback for those actions.

## Updates and containers

The initial update check uses local metadata. A stale or absent cache cannot establish that the host is current. Refresh and system upgrade are separate decisions. Never assume packages are available in every distribution's enabled repositories. The Docker security check inspects selected fields, keeps findings visible when recording an exception and never recreates containers. Published ports and actual external reachability can differ.

## Disposable integration tests

Use a fresh, fully booted VM with independent console access. Install OpenSSH server and client, sudo, systemd, Fail2ban with the systemd backend, account tools, and the platform's firewall. Enable key-based login on loopback. For Debian or Ubuntu include UFW, nftables, iptables and jq. For Fedora or RHEL use firewalld with an active zone. Keep this test separate from Docker networking and unrelated firewall policies. Use a normal administrative login with the system's security policy intact.

Only in that disposable VM create `/etc/penguinops-test-vm` containing exactly `PENGUINOPS_DISPOSABLE_VM`. Run `sudo bash tests/test_security_integration.sh`. It creates a temporary user and key, tests SSH, changes configuration and checks restoration. Root-only operation backups remain. Exit 77 indicates skipped prerequisites. Discard the VM afterward.

For container updates, `sudo bash tests/test_docker_integration.sh` starts a separate daemon with private storage and socket. It requires dockerd, network access to pull BusyBox and a disposable test machine.

Reference material includes [OpenSSH](https://man.openbsd.org/sshd_config), [UFW](https://manpages.ubuntu.com/manpages/jammy/man8/ufw.8.html), [firewalld](https://firewalld.org/documentation/man-pages/firewall-cmd.html) and [Docker packet filtering](https://docs.docker.com/engine/network/packet-filtering-firewalls/).
