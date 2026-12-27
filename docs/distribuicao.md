# PenguinOps pelo GitHub Releases

O PenguinOps funciona em Bash 5 ou superior. Depois de instalar o DEB ou o RPM, abra o menu de qualquer diretório, inclusive em uma sessão SSH. Use sua conta normal.

```bash
penguinops
penguinops --lang pt-BR
penguinops --overview
penguinops --search ssh
penguinops --help
```

## Escolha o pacote

Em [Releases](https://github.com/TitanniOpen/PenguinOps/releases), baixe um pacote e o arquivo `SHA256SUMS` da mesma versão. A [primeira versão é a 1.0.0](releases/1.0.0.md). Para versões posteriores, substitua esse número pelo da versão escolhida.

| Arquivo | Destino |
| --- | --- |
| `penguinops_1.0.0_all.deb` | Debian, Ubuntu e derivados |
| `penguinops-1.0.0.noarch.rpm` | Fedora, RHEL, Rocky Linux e AlmaLinux |
| `penguinops-1.0.0.tar.gz` | Instalação portátil em GNU/Linux |

Na pasta dos downloads, execute `sha256sum --check --ignore-missing SHA256SUMS`. Verifique se o nome do arquivo baixado aparece com o resultado `OK`. Em caso de divergência, descarte o arquivo e confira a origem do download.

### Debian e Ubuntu

```bash
sudo apt install ./penguinops_1.0.0_all.deb
penguinops --lang pt-BR
```

Para remover, execute `sudo apt remove penguinops`.

### Fedora, RHEL, Rocky Linux e AlmaLinux

```bash
sudo dnf install ./penguinops-1.0.0.noarch.rpm
penguinops --lang pt-BR
```

Para remover, execute `sudo dnf remove penguinops`.

### Versão portátil

Extraia a pasta completa em um diretório sob seu controle. O lançador encontra os arquivos a partir da própria localização.

```bash
tar -xzf penguinops-1.0.0.tar.gz
cd penguinops-1.0.0
./penguinops --lang pt-BR
```

Para executar `penguinops` de qualquer diretório na sessão atual, use `export PATH="$PWD:$PATH"` dentro da pasta extraída. Remova essa referência ao aposentar a cópia.

## Estrutura e automações

Os pacotes instalam `/usr/bin/penguinops` como link para o lançador em `/usr/share/penguinops/`. Essa pasta contém `bin`, `checks`, `lib`, `locales`, `tools`, a documentação, a identidade visual, a versão e a licença. O aplicativo mantém os caminhos relativos. Os scripts continuam disponíveis para automações.

```bash
bash /usr/share/penguinops/checks/selfcheck.sh --lang pt-BR
bash /usr/share/penguinops/bin/po-server.sh --module incident
```

O primeiro comando verifica arquivos e dependências. Avisos sobre ferramentas opcionais permitem continuar. O segundo lista diagnósticos. Instale apenas as dependências necessárias para as ações escolhidas.

## Atualização e remoção

Baixe a nova versão, confira a soma e repita o comando de instalação com o novo arquivo. Na versão portátil, extraia em outra pasta, faça a verificação e atualize as referências. Antes de remover ou trocar a instalação, conclua qualquer recuperação pendente de [acesso](hardening.md) ou [Docker](../tools/docker/README.md). Preserve os backups, os estados de recuperação e as configurações externas.

Os arquivos baixados do GitHub não cadastram fontes no APT ou no DNF. Repositórios próprios com atualizações automáticas ficam para uma etapa futura.

## Como uma versão chega aos downloads

O [fluxo de publicação](releases/README.md) testa os três formatos antes de tornar a versão pública. O merge autorizado de `develop` em `master` inicia a reconstrução, o envio para um rascunho e a verificação dos quatro arquivos. O ensaio manual permite testar o processo sem criar uma tag.

[Guia em português](pt-BR.md) · [Dependências](../install/README.md) · [Guias](README.md)
