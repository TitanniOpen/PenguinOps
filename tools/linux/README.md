# Bash environment

```bash
bash tools/linux/generate_bashrc.sh
bash tools/linux/generate_bash_aliases.sh
source tools/linux/autorun.sh
```

The first two commands preview a profile or aliases. `--output-file FILE` chooses a new destination and `--install` selects the corresponding dotfile in the home directory. Use `--home-dir DIR` or `--user USER` for the target. A generated profile replaces the whole file, with a private backup when a file exists. Review the preview before answering yes. `--yes` skips the prompt.

Of the two generators, only `generate_bashrc.sh` accepts `--scripts-root DIR` and `--no-local-bin`. The first passes a trusted directory tree to `autorun.sh`. The second skips adding `$HOME/.local/bin` to PATH.

Sourcing `autorun.sh` applies aliases and initializes an existing user-owned pyenv executable in the current shell. It preserves shell error options. `--install-bashrc` adds a quoted source line after confirmation. `--scripts-root DIR` adds a trusted directory tree to PATH. `--autorun-dir DIR` loads all shell modules from the selected directory. Check ownership and contents first. `--allow-install` offers to install missing optional commands in this session only. Source these tools as the intended user.
