# Reporting security issues

Use the repository's private vulnerability reporting feature when enabled, or contact a maintainer through a verified private channel. If you cannot find a private channel, request one without publishing operational details.

Include the affected revision, distribution, Bash version, module, expected behavior and a minimal reproduction using disposable data. Remove credentials, private keys, tokens, host addresses, raw Docker inspection data and unredacted logs.

For a failed server operation, use the [recovery guide](docs/hardening.md). Retain the protected operation directory and verify access from an independent session before retrying.
