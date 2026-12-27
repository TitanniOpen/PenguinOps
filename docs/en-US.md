# PenguinOps · Getting started

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

After [installing](../install/README.md) a DEB or RPM, run `penguinops --lang en-US` from any directory, including over SSH. Use a regular account. For the commands below, start in `/usr/share/penguinops`, the portable directory or a source checkout. Keep the full directory tree together.

```bash
export PO_LANG=en-US
bash checks/selfcheck.sh
./penguinops
```

Select an `[Unavailable]` action to see which tools are missing. In an interactive menu you can confirm installation and resume the action after the tools are checked again. Enter declines, even with `--no-confirms`. Direct commands and redirected menus only suggest how to install missing dependencies.

The hub has six renumbered areas. Use `1` for server diagnostics, `2` for security and access, `3` for backups, `4` for containers, `5` for certificates and keys, and `6` for the shell. Review any saved key sequences. Both `5 → 7` and `2 → 7` open the same SSH key generator.

Use `↑` and `↓` to move through the options and footer shortcuts. `Enter` selects the highlighted item. You can still type a number or shortcut and press `Enter`. Returning to a menu restores the page and selection.

Press `Enter` after reading the result to return to the menu. A batch pauses once at the end. Direct commands and redirected sessions skip this pause. Log queries highlight errors and warnings. Use `NO_COLOR=1` to disable colors.

Use `O` for the overview, `R` for a guided security review, `I` to check the installation, `/` to search, `L` to change language and `?` for help. Use `0` to go back or `/0` to cancel a form. When shown, `P` goes to the previous page and `N` to the next. Search for `Certbot` to see each related action once.

In diagnostics, `C` prints the full catalog. In a group, enter `1,3` to review two commands or `F 1` to mark a favorite. `A` or `All` selects the full filtered list.

These examples show local metrics, list read-only checks and simulate a Docker update. The simulation does not pull images. Add `--run` to a server module to execute its read-only checks.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

Creating backups, keys and certificates needs no extra confirmation. Routine changes use yes/no questions that default to no. Deleting backups, pruning the journal and changing access require `CONFIRM`. Run `./penguinops --no-confirms` to skip typing the word for this session. Yes/no questions remain active. Answer with `yes` or `no`, or just `y` or `n`.

Before an SSH or firewall change, keep your session open, test a second login and run `sudo -v`. Recheck access afterward. Within five minutes, type `CONFIRM` or answer yes with `--no-confirms` to keep the change. Otherwise the tool attempts recovery. Use the operation’s `RESTORE.txt` for manual recovery.

The backup routine keeps existing archives by default. `--dry-run-clean` creates the selected backups and previews retention. `--clean` requests deletion. Container recovery cannot undo writes to volumes.

[Detailed guides](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
