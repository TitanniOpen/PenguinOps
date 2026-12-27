# Certificates

```bash
bash tools/certificates/certbot_check_services.sh
bash tools/certificates/certbot_renew_certificates.sh
bash tools/certificates/generate_ca.sh --name lab --days 365 --algorithm ed25519 --output-dir "$HOME/pki"
bash tools/certificates/generate_client_keys.sh --ca-searchpath "$HOME/pki" \
  --client-name workstation --days 30 --output-dir "$HOME/pki"
```

`certbot_install.sh` shows the APT or DNF plan for the configured repositories. `--yes` skips its yes/no question. The renewal tool calls `certbot renew --dry-run`, which can use the network and invoke configured hooks. Run it with the permissions your Certbot setup needs.

Choose Ed25519 or 4096-bit RSA for the CA. The client tool uses P-384 and checks the signing key against the CA certificate. For direct selection, pass `--ca-cert-file CRT --ca-key-file KEY`. The subject uses the supplied common name. Store private keys outside the checkout. Generated CA and client keys have restricted permissions and no passphrase.

The certificate copy tool also proposes restoring mode `0600` when `privkey_last.pem` grants access to the group or other users, even if its contents are current.

`letsencrypt_create_latest_files.sh --certs-dir DIR` selects the highest complete numeric generation of `cert`, `chain`, `fullchain` and `privkey` PEM files in the archive directory. It checks the certificate/key pair and full chain contents, previews changes, and replaces individual `*_last.pem` copies after a yes/no prompt. `--yes` skips that prompt. Each file is staged individually. Verify the complete set before reloading a service.
