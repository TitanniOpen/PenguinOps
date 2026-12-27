# Docker image updates

```bash
bash tools/docker/upgrade_container_image.sh --all --dry-run
bash tools/docker/upgrade_container_image.sh --container-name api --container-name worker
bash tools/docker/upgrade_container_image.sh --all --exclude db --dry-run
```

The first and third commands use `--dry-run` to inspect the daemon without pulling images or creating state. With no selection the tool opens an interactive list. `--all` targets containers, including stopped ones. Each reference is pulled once and only changed image IDs cause replacement. Tags and digests remain pinned to the reference supplied by the container. ID-only and `local/` images are skipped. Other pull failures leave the original intact and count as errors.

Use a local Unix socket. The tool selects `DOCKER_CONTEXT`, `DOCKER_HOST` or the current context in that order. CLI and Engine API use the same endpoint. The account must already have access and registry credentials. Use `docker login` separately and keep `DOCKER_CONFIG` and any credential helpers available to the same account. The updater does not invoke sudo.

## Operation and recovery

Selections and exclusions use the same inventory. You can use a name, full ID or unique ID prefix. An exact name takes precedence. Exclusions apply before the confirmation prompt, even when the same container was selected by ID.

Interactive updates ask once for the selected batch before pulling any images. Press Enter to cancel. For automation, give an explicit selection plus `--unattended`. This skips confirmation and allows downtime. Keep the state directory persistent and shared by every invocation for that daemon. Use `--state-dir /absolute/path` or `PO_DOCKER_STATE_DIR` to override `/var/lib/penguinops/docker-update`. The directory must belong to the caller and must not be group or world writable. A lock per canonical socket prevents concurrent updates. A remaining lock file alone does not mean a process holds it.

The tool recreates containers sequentially from their effective configuration. It preserves named and anonymous volumes, bind mounts, ports, networks, aliases, labels, restart policies and the stopped state. It temporarily disconnects the original to free network addresses. Compose files remain unchanged. Swarm, AutoRemove, VolumesFrom, shared namespaces, paused and transitional states are rejected. Coordinate dependent services and pause other management tools yourself.

The default health window uses start period plus retries times interval and timeout, plus 30 seconds of margin. `--health-timeout N` overrides this in seconds. Without a health check the running replacement is observed for ten seconds. A failed replacement triggers an attempt to restore the original container, name, networks and running state. This cannot roll back data writes or database migrations. No volumes or unused images are pruned.

After rollback, `attempt-*-reverted` directories contain state, health information and up to 16 KiB of recent logs. Treat logs as sensitive. A `pending-*` directory blocks further updates. Inspect its `state.json` and compare the recorded IDs, networks, names and volumes with `docker inspect` before intervening. Restore service and verify data before archiving the pending directory outside the state path. An interrupted job, host crash or failed recovery can require manual repair.

Exit codes are `0` for success including no changes, `1` for operational or partial failure and `2` for invalid arguments. A recovery failure stops the batch.

If removing the original container fails or its response is lost, PenguinOps keeps the replacement and stops the batch. Inspect both IDs in the pending operation before manual recovery. The original may already be gone.

See [Docker Engine API](https://docs.docker.com/reference/api/engine/) and [registry authentication](https://docs.docker.com/reference/cli/docker/login/).
