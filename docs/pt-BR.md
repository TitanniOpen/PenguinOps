# PenguinOps · Primeiros passos

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

Depois de [instalar](distribuicao.md) o DEB ou RPM, execute `penguinops --lang pt-BR` de qualquer diretório, inclusive por SSH. Use sua conta normal. Para os exemplos abaixo, abra `/usr/share/penguinops`, a pasta da versão portátil ou a raiz do projeto. Mantenha a estrutura de diretórios.

```bash
export PO_LANG=pt-BR
bash checks/selfcheck.sh
./penguinops
```

Selecione uma ação marcada como `[Indisponível]` para ver quais ferramentas faltam. No menu interativo, você pode confirmar a instalação e retomar a ação após uma nova verificação. Pressionar Enter recusa a instalação, mesmo com `--no-confirms`. Comandos diretos e menus com entrada ou saída redirecionada apenas orientam como instalar as dependências ausentes.

O menu foi renumerado. Use `1` para diagnósticos do servidor, `2` para segurança e acessos, `3` para backups e retenção, `4` para contêineres, `5` para certificados e chaves e `6` para o ambiente do shell. Revise sequências de teclas salvas. Tanto `5 → 7` quanto `2 → 7` abrem o mesmo gerador de chaves SSH.

Use `↑` e `↓` para percorrer as opções e os atalhos do rodapé. `Enter` seleciona o item destacado. Você também pode digitar um número ou atalho e pressionar `Enter`. Ao voltar, o menu mantém a página e o destaque.

Use `V` para a visão geral, `R` para a revisão guiada de segurança, `C` para checar a instalação, `/` para buscar, `I` para trocar o idioma e `?` para ajuda. Use `0` para voltar ou `/0` para cancelar um formulário. Quando houver várias páginas, `A` volta à anterior e `P` avança para a próxima. Busque `Certbot` para ver cada ação relacionada uma única vez.

Em Diagnósticos, `C` lista o catálogo completo. Dentro de um grupo, digite `1,3` para conferir dois comandos ou `F 1` para marcar um favorito. `T` ou `Todos` seleciona a lista inteira com os filtros atuais.

O resultado fica na tela até você pressionar `Enter`. Em um lote, a pausa acontece uma única vez, no final. Voltar ou cancelar um formulário dispensa essa pausa. Comandos diretos e menus com entrada ou saída redirecionada também dispensam a pausa.

Verde indica sucesso, amarelo indica atenção e vermelho indica falha. Nas consultas de logs, o PenguinOps destaca marcadores como `ERROR` e `WARN`. Monitores ao vivo mantêm a exibição original. Use `NO_COLOR=1` para desativar as cores.

Estes exemplos mostram os dados locais, listam verificações de leitura e simulam uma atualização do Docker sem baixar imagens. Para executar as verificações de leitura de um módulo, acrescente `--run` ao comando do servidor.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

Criar backups, chaves e certificados dispensa confirmação extra. Tarefas de rotina usam sim/não, com “não” como padrão. Excluir backups antigos, limpar o journal ou mudar acessos exige `CONFIRM`. Use `./penguinops --no-confirms` para dispensar essa digitação na sessão. As perguntas de sim/não continuam. Responda com `sim` ou `não`, ou apenas `s` ou `n`.

Antes de alterar SSH ou firewall, mantenha a sessão aberta, entre por outra conexão e teste `sudo -v`. Depois da alteração, teste de novo. Para manter a mudança, digite `CONFIRM` ou responda `s` com `--no-confirms` dentro de cinco minutos. Sem confirmação, a ferramenta tenta reverter a mudança. Para recuperação manual, siga o `RESTORE.txt` da operação.

A rotina de backup preserva os arquivos existentes por padrão. `--dry-run-clean` cria os backups selecionados e simula a limpeza. `--clean` solicita a exclusão. A recuperação de um contêiner não desfaz gravações nos volumes.

[Guias detalhados](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
