# SSH keys

```bash
bash tools/ssh/generate_ssh_keys.sh --type ed25519 --name workstation \
  --comment "workstation" --output-dir "$HOME/.ssh"
```

Use `--type rsa` for 4096-bit RSA. The tool delegates passphrase entry to `ssh-keygen`. Use `--empty-passphrase` only when you deliberately want an unencrypted key. Existing destinations are refused. Keep `*.openssh.key` private and distribute only `*.openssh.pub`. Compare the reported fingerprint before [installing a public key](../../docs/hardening.md).
