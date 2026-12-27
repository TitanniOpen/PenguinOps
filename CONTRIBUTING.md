# Contributing

Keep the entry points and command-line arguments compatible. Document changes to defaults and output that can affect automation. Use Bash and the existing helpers. Keep command arguments in arrays and translations in data files. For each new message add the same key to all seven catalogs and check the interface in a narrow terminal.

Run `bash tests/run.sh` from the repository root. The default tests operate on temporary files and command doubles. Add a small regression test for each change in behavior. Use ShellCheck on affected scripts. Keep privileged [integration tests](docs/hardening.md) separate and record which distributions you tested.

For user-facing changes, update [the release draft](docs/releases/unreleased.md) in English using the [SDrive release note format](docs/releases/README.md#release-note-format). Describe the effect on users and any action they need to take.

Keep credentials, generated keys, state and real reports out of patches. Contributions are distributed under [GPL-3.0-or-later](LICENSE).
