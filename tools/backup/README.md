# Backups

Run from the checkout root. Specify an existing writable destination for individual folder and volume backups. Keep it outside the source tree. The home tool supports a nested output directory and excludes it. The routine creates its destination tree.

```bash
mkdir -p "$HOME/Backups"
bash tools/backup/backup_generico.sh --sourcefolder "$HOME/Documents" \
  --outputfolder "$HOME/Backups" --filename documents --consider-files '*.pdf'
bash tools/backup/backup_home_folder.sh --target-dir "$HOME" \
  --output-dir "$HOME/Backups" --exclude Downloads --max-size 500M
bash tools/backup/backup_routine.sh --skip-etc --skip-docker --dry-run-clean
```

The first command with a pattern includes matching regular files recursively. Omitting the pattern archives the folder. Home backups exclude `.cache` and `__pycache__`. Repeat `--exclude` for more tar patterns. Omit `--max-size` to include large files. The size estimate covers the source before filters and compression. The script checks readability of the resulting tar archive and publishes it without replacing an existing file. A readable archive alone does not verify application consistency. Test restores into a new private directory.

| Root tool | Inputs |
| --- | --- |
| `backup_configs_folder.sh` | `--backup-dir DIR --items ssh,letsencrypt,docker` selects top-level directories under `/etc` |
| `backup_docker_volume.sh` | `--docker-volumes-dir DIR --output-dir DIR --volume-name NAME` |
| `backup_docker_allvolumes.sh` | `--docker-volumes-dir DIR --output-dir DIR` with optional repeatable `--ignore-volume NAME` and `--include-metadata` |
| `backup_routine.sh` | `--user USER`, `--home-dir DIR`, `--backup-root DIR`, `--etc-items LIST`, `--home-max-size SIZE` and volume options. Skip work with `--skip-etc`, `--skip-home` or `--skip-docker`. Root is needed for the system and Docker steps. |

The routine defaults to the original user's `Backups` directory with `Server_etc`, `User_home` and `Docker/Volumes` subdirectories. It includes Docker metadata if available unless `--no-include-metadata` is given. Inspect the real Docker data root, exclude remote volumes explicitly and quiesce applications before copying live data. Protect the destination separately. Archives may contain keys and are unencrypted.

## Retention

```bash
bash tools/backup/backup_clean.sh --backups-folder "$HOME/Backups" \
  --months-retention 6 --weeks-retention 3 --days-retention 6 --dry-run
```

Only regular single-link files with a valid UTC name such as `2001-01-01T01-00-00Z_M_penguinops_documents.tar.gz` or the corresponding `metadata.db` qualify. The first day of the month uses `M`, other Sundays use `W`, and other days use `D`. Retention uses the date in each name. Unmarked legacy files require manual review. Use a trusted directory and keep other writers out during cleanup.

By default the cleanup command only lists candidates. Replace `--dry-run` with `--apply` and type `CONFIRM` to delete.

Retention uses one UTC date for all three limits. If the target month is shorter, the monthly cutoff falls on its last day. For example, six months before August 31, 2026 is February 28, 2026. An archive dated March 1 stays in the backup set.

`backup_routine.sh` skips cleanup by default. Use `--dry-run-clean` to preview retention **after creating the selected backups** or `--clean` to apply the 6/3/6 policy.

With `--no-confirms`, an explicit `--apply` or `--clean` deletes eligible files without waiting for the typed word. The menu still asks whether to apply retention. For unattended deletion, `--unattended` still requires `--apply` or `--clean`. Deletion cannot be undone.
