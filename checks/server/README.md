# Server catalog

From the hub, choose `1` to open the eleven modules. Use `12` to browse the filtered list or `13` to set filters. The following shortcuts are for English. Other languages show their own keys in the footer. Press `C` to print all 196 command descriptions and commands without running them. Each command shows its effect and any need for sudo. The CLI still accepts `read`, `change`, `user`, `sudo` and `all` in every language.

Run `bash bin/po-server.sh --menu`. Pick a module and a group. Select commands with `↑`, `↓` and `Enter`, a number or a list such as `1,3`. `P` and `N` change pages and `A` or `All` selects the filtered list across pages. The `F #` shortcut toggles the last command highlighted on the page. Type `F 1,3` to toggle specific session favorites.

Return to the server menu for `F`, `/` and filters. Press Ctrl+C to stop a live monitor. Interactive storage scans accept an absolute path, depth, result count, minimum size and a choice about crossing filesystems.

```bash
bash bin/po-server.sh --all --effect change
bash bin/po-server.sh --search journalctl --privilege sudo
bash bin/po-server.sh --module resources --privilege user --run --strict
```

The first two examples only list. The third runs diagnostics. `user` means the command runs as the caller, which includes root when launched as root. `sudo` requests elevation. Limiting journal retention by age or size deletes entries and requires `CONFIRM` unless you pass `--no-confirms`. Forced log rotation uses a yes/no prompt, covered by the batch question in the menu. All three changes lack automatic rollback. The flag keeps the default read-only filter for `--run`.

Module names are `incident`, `logs`, `services`, `network`, `storage`, `resources`, `processes`, `users`, `containers`, `web` and `databases`. A service, disk path or log location shown in the catalog may be absent on your server. Read the command before executing it. Raw logs and process lists may contain credentials.
