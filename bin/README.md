# Launchers

Run `penguinops` after package installation or `./penguinops` in a portable directory. Both invoke the same menu and forward all arguments.

Run `bash bin/po-menu.sh` to open the hub or `bash bin/po-server.sh --menu` for [server diagnostics](../checks/server/README.md). Both launchers accept `--help`, `--overview` and `--lang CODE`. Search in the hub opens a selection. Server CLI search prints matching command details.

## Shortcut map

Letter shortcuts in this table apply to English.

| Previous hub option | New route |
| --- | --- |
| 1 Security | 2 |
| 2 Installation check | I |
| 3 Security review | R or 2 → 1 |
| 4 Help | ? |
| 5 Backups | 3 |
| 6 Certificates | 5 |
| 7 SSH keys | 5 → 7 or 2 → 7 |
| 8 Linux environment | 6 |
| 9 Diagnostics | 1 opens modules directly. Use C there to print the full catalog. |
| 10 Overview | O |
| 11 Containers | 4 |

Some submenus have also been renumbered. Inspect the new labels before selecting an action. A shortcut opens the same tool as its main listing. Search returns one entry per action and accepts technical terms such as `Certbot`, `sshd_config` and `Docker`. In English, press `S` in the results to search the server command catalog and use `N` and `P` to change pages. Follow the displayed shortcuts in other languages. Numbers stay the same across pages.

Both launchers accept `--no-confirms` to skip typing `CONFIRM` for that run. Yes/no prompts and the SSH and firewall recovery timer remain active. See [confirmation levels](../docs/usage.md#confirmations).
