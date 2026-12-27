# Releasing PenguinOps

The official repository is [TitanniOpen/PenguinOps](https://github.com/TitanniOpen/PenguinOps). Use `develop` for development. A successful release publishes tag `X.Y.Z` and title `vX.Y.Z` at the authorized merge commit. The first release is [1.0.0](1.0.0.md). Before any stable release exists on GitHub, the workflow accepts only that version. Its tag is `1.0.0` and its title is `v1.0.0`.

```mermaid
flowchart TD
    A[Manual run on develop] --> C[Checks and packaging]
    B[Local develop PR to master] --> C
    C --> D[Verify DEB, RPM, portable archive and SHA256SUMS]
    D --> E[Manual run ends with a temporary artifact]
    D --> F[PR requires Release readiness]
    F --> G[Maintainer merges the PR]
    G --> H[Repeat checks and builds on the merge commit]
    H --> I[Upload the four files to a draft]
    I --> J{All digests and master SHA match?}
    J -->|Yes| K[Publish and verify the tag]
    J -->|No| L[Stop for review]
```

## Repository setup

Set `develop` as the default branch. For the first release, start `master` from the common baseline before the release commit. The baseline can be unversioned. Keep the release changes on `develop` so they can be reviewed in a PR. Enable GitHub Actions. Require pull requests, an up-to-date branch and the **Release readiness** check for `master`. Restrict merges to `@anderbytes` and apply protections to administrators. Use a merge commit to keep the prior `master` as its first parent. The publishing job needs write access to contents and read access to pull requests. Other jobs use read-only permissions.

## Release note format

Follow [SDrive's release notes](https://github.com/TitanniOpen/SDrive/releases/tag/1.0.20). See [PenguinOps 1.0.0](1.0.0.md) for a complete example. GitHub displays the version in the title. Start the body directly with the first applicable `###` heading.

Use these sections in order, skipping any that have no entries.

1. `### Added` for new capabilities.
2. `### Improved` for changes to existing features.
3. `### Fixed` for problems users can recognize.
4. `### Security and dependency updates` for relevant security fixes and dependency changes.
5. `### Installer and build` for platform support, downloads and verification.
6. `### Upgrade notes` at the end of every release. Cover any precautions, package names and installation or migration steps that apply.

Write short English bullets. Group related changes and explain their effect on users. Omit internal housekeeping. Use bold for menu labels and backticks for commands and paths. Leave one blank line after each heading and between sections. Start each bullet with `- ` and keep it on one line.

## Prepare a release

1. Maintain [the draft](unreleased.md) with user-facing changes in English. Review the changes since the previous release, including migration and recovery notes.
2. Keep `VERSION` at `1.0.0` for the first release. For later releases, increase the stable three-part number on `develop` and verify that the previous `master` version matches the latest stable release on GitHub. Move the sections below `# Unreleased` to `docs/releases/X.Y.Z.md` and complete the upgrade instructions. Reset the draft to `# Unreleased`. Keep the notes current while the PR is open.
3. Run `gh workflow run release.yml --ref develop` for a rehearsal. The temporary artifact expires after one day. Manual runs never create a tag or release.
4. Open a PR from this repository’s `develop` to `master`. Review the notes, version, upgrade tests and package checksums. After 1.0.0, the workflow builds both the candidate and the first parent to test upgrades from `master`. Only the designated maintainer’s merge authorizes publication.
5. Check [Releases](https://github.com/TitanniOpen/PenguinOps/releases) for the three packages and `SHA256SUMS`. Bring `master` back into `develop` before the next release.

## Local builds

Use a clean Linux checkout with Git, Bash 5, GNU tar, gzip, coreutils, `dpkg-deb` and `rpmbuild`. Run `bash packaging/build.sh` from the root. The build reads committed files from `HEAD` and requires `dist/` to be absent. Move previous results aside first. Run `bash tests/test_portable.sh` to verify the checksums and exercise the unpacked commands.

Run `bash tests/test_packages.sh debian:13` on a disposable Docker runner. Repeat with `ubuntu:24.04`, `fedora:44` and `rockylinux/rockylinux:9`. To test an upgrade, pass a second argument pointing to a directory containing the previous version’s packages. Tests install packages only inside temporary containers, run the launcher as an unprivileged user and verify removal. The separate [system integration tests](../hardening.md#disposable-integration-tests) require a disposable VM.

## Interrupted publication

Only the merge run may publish. Use **Re-run failed jobs** on the original run as the same maintainer while its artifacts are available. The workflow reuses a bot-owned draft only when its metadata, target and uploaded files match. A conflicting draft, invalid checksum, existing tag or newer commit on `master` stops the job. Inspect the draft, tag and workflow logs before retrying. Never move an existing tag to work around a failure.
