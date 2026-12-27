# Configuration

No credentials or machine-specific configuration files are shipped. Use command flags or set environment variables in the invoking session. No setting is written on exit.

| Variable | Meaning |
| --- | --- |
| `PO_LANG` | `en-US` by default. Also accepts `pt-BR`, `es`, `de`, `fr`, `it` and `zh-CN`. Entry point `--lang` takes precedence. |
| `NO_COLOR`, `FORCE_COLOR` | A nonempty value disables or requests ANSI colors. `NO_COLOR` wins. |
| `COLUMNS`, `LINES` | Optional terminal size hints. |
| `PO_LOG_VACUUM_TIME`, `PO_LOG_VACUUM_SIZE` | Suggested journal cleanup limits. Defaults are `14d` and `500M`. |
| `PO_DOCKER_STATE_DIR` | Persistent, private, absolute directory. `--state-dir` takes precedence. |

Language catalogs in [locales](../locales) are tab-separated data with one key and one value per line. A missing translation uses the English entry. Catalog text is never executed as shell code.
