# Using PenguinOps

## Start here

Run `penguinops` after package installation. For the script examples in this guide, start in `/usr/share/penguinops`, the extracted directory or the repository root. Keep the directory tree together and use a normal account.

```bash
bash checks/selfcheck.sh
./penguinops
```

Use `↑` and `↓` to move through the six areas and the shortcuts below them. `Enter` opens the highlighted option, starting with the first one. You can also type a number or shortcut and press `Enter`. Returning to a menu restores the page and selection. Redirected input or output and terminals set to `TERM=dumb` keep line-based input.

In English, use `O` for a detailed overview, `R` for a guided security review or `I` to check the PenguinOps installation. Use `L` to change language. When shown, `P` and `N` switch pages. Letter shortcuts follow the active language. Check the footer after switching languages or before replaying saved keystrokes.

In every language, use `/` to search, `?` for help, `0` to return and `/0` to cancel a hub form.

After an action, press `Enter` to return to the menu. A group of diagnostics pauses once after the last result, including when `--strict` stops the group early. Going back or leaving a form takes you straight to the previous menu. Direct commands and menus with redirected input or output skip this pause.

| Key | Area | Example |
| --- | --- | --- |
| 1 | Server diagnostics | Browse logs, services and resources |
| 2 | Security and access | Review SSH, sudo, firewall rules and updates |
| 3 | Backups and retention | Back up files or volumes and review expired archives |
| 4 | Containers | Inspect Docker or Podman and simulate Docker updates |
| 5 | Certificates and keys | Inspect Certbot, issue certificates or generate SSH keys |
| 6 | Shell environment | Preview and install Bash profiles and aliases |

The default language is `en-US`. Pass `--lang pt-BR` to an entry point or export `PO_LANG=pt-BR` for all scripts. System commands keep their own locale. Results use green for success, yellow for warnings and red for failures. Log queries highlight severity markers such as `ERROR` and `WARN`. Live monitors keep their own display. Set `NO_COLOR=1` for plain text. Text labels describe the impact of an action even without color.

The home screen reads local metrics. The full overview also queries the local package cache. A question mark means the value could not be verified. No startup step installs packages, schedules work or changes your shell.

For automation, `checks/selfcheck.sh` now exits with status `1` when required files are missing or unreadable. Warnings alone, including missing optional commands, still return `0`.

## Common tasks

| Goal | Entry point |
| --- | --- |
| View host resources, failed units and cached updates | `./penguinops --overview` |
| Search the actions and command catalog | `./penguinops --search ssh` |
| Browse 196 commands in 11 modules | `bash bin/po-server.sh --menu` |
| List user-level log diagnostics | `bash bin/po-server.sh --module logs --privilege user --effect read` |
| Review SSH, firewall, sudo, Fail2ban, updates and Docker | `bash checks/security.sh --all` |
| Prepare a server step by step | `bash checks/security.sh --onboarding` |
| Check files, permissions and optional commands | `bash checks/selfcheck.sh --verbose` |
| Inspect a container update without pulling images | `bash tools/docker/upgrade_container_image.sh --all --dry-run` |

The server catalog lists commands by default. `--run` selects read-only diagnostics unless you explicitly set `--effect change` or `--effect all`. Read operations can still need sudo and can display sensitive data. `--strict` stops a batch on errors, including failures inside pipelines and compound commands. Live monitors run only as individual selections. Search previews in the server CLI cannot be combined with `--run`.

## Missing tools

Menus mark actions that need a missing command or plugin with `[Unavailable]`. Select the action to see what is missing and the proposed installation command. In an interactive menu, answer yes to install from configured repositories. Enter declines, even with `--no-confirms`. PenguinOps rechecks the tools before resuming the original action with its usual confirmations.

Direct commands and redirected menus show guidance only for missing dependencies. Explicit installers remain available. A diagnostic batch skips unavailable entries, and `--strict` stops at the first one. A server CLI run exits with status 1 if every runnable selection is blocked. See the [installation guide](../install/README.md) for package and Docker behavior.

## Confirmations

For yes/no prompts, enter the displayed word or its initial in the active language. The exact confirmation word `CONFIRM` stays the same in every language.

| Action | Default prompt |
| --- | --- |
| Create backups, SSH keys, a CA or client certificates | No extra confirmation after the form |
| Write shell files, install packages, update the OS, configure Fail2ban, create a local account, refresh certificate copies, force log rotation or update a Docker batch | Yes/no, default no |
| Delete expired backups, prune the journal, authorize a public key, change sudo access, SSH or firewall rules | Type `CONFIRM` exactly |

Run `./penguinops --no-confirms` to skip the typed word for this session. The same option works with `bin/po-server.sh`, `checks/security.sh`, `backup_clean.sh` and `backup_routine.sh`. It leaves yes/no choices, sudo authentication and the default preview modes in place. Once you request deletion, eligible files can be removed immediately. For SSH and firewall changes, test a fresh login and sudo, then answer yes before the [recovery timer](hardening.md) expires.

## Platform and privileges

Use Bash 5 and GNU/Linux utilities. The portable archive works without a package manager. The [installation guide](../install/README.md) lists feature dependencies. Run elevated operations only from a trusted checkout that other users cannot modify.

| Platform | Package operations | Administrator group | Guided firewall |
| --- | --- | --- | --- |
| Debian, Ubuntu | APT | `sudo` | UFW or an active firewalld |
| Fedora, RHEL, Rocky Linux, AlmaLinux, CentOS | DNF 4 or 5 | `wheel` | Active firewalld zone |
| Other Linux | Available diagnostics | Inspect manually | Guided changes disabled |

Repository contents, service names and effective sudo policies vary. Use the security review to verify the current host. For SSH and firewall changes, keep a second connection and independent console access available. Read [recovery instructions](hardening.md) first.

## Tools and migration

- [Server diagnostics](../checks/server/README.md) include incident triage, logs, services, networking, storage, performance, processes, users, containers, web/TLS and databases.
- [Backups](../tools/backup/README.md) verify archives before publication. The routine **no longer prunes by default**. Use `--dry-run-clean` to preview or `--clean` to request deletion. Only new, marked filenames qualify. The home backup has no implicit size cap. Check free space and set exclusions explicitly.
- [Docker](../tools/docker/README.md) compares image IDs, recreates changed containers and attempts recovery on failure. Podman diagnostics remain available in the server catalog.
- [Certificates](../tools/certificates/README.md) and [SSH keys](../tools/ssh/README.md) use private output permissions. Certificate copies require a complete numbered set. The default certificate subject uses the supplied common name.
- [Shell setup](../tools/linux/README.md) previews generated files by default. Adding a scripts tree to PATH requires `--scripts-root`.
- **Menu numbers have changed.** Review [the shortcut map](../bin/README.md) before replaying recorded keystrokes, particularly with `--no-confirms`. For automation use the existing script entry points and their documented flags.

See [configuration](../config/README.md), [security reporting](../SECURITY.md) and [contributing](../CONTRIBUTING.md). In a development checkout, run `bash tests/run.sh` for isolated tests. The two system integration tests are separate and opt-in.
