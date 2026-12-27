# PenguinOps · Primi passi

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

Dopo aver [installato](../install/README.md) il pacchetto DEB o RPM, eseguire `penguinops --lang it` da qualsiasi directory, anche tramite SSH. Usare il proprio account. Per gli esempi seguenti, aprire `/usr/share/penguinops`, la cartella della versione portatile o la directory principale del progetto. Mantenere la struttura delle cartelle.

```bash
export PO_LANG=it
bash checks/selfcheck.sh
./penguinops
```

Seleziona un’azione contrassegnata da `[Non disponibile]` per vedere quali strumenti mancano. Nel menu interattivo puoi confermare l’installazione e riprendere l’azione dopo una nuova verifica. Invio rifiuta l’installazione anche con `--no-confirms`. I comandi diretti e i menu con input o output reindirizzato indicano solo come installare le dipendenze mancanti.

La numerazione del menu è cambiata. Usare `1` per la diagnostica del server, `2` per sicurezza e accessi, `3` per i backup, `4` per i container, `5` per certificati e chiavi e `6` per la shell. Verificare le sequenze di tasti salvate. Sia `5 → 7` sia `2 → 7` aprono lo stesso generatore di chiavi SSH.

Usare `↑` e `↓` per scorrere le opzioni e le scorciatoie in fondo al menu. Premere `Invio` per scegliere la voce evidenziata. È anche possibile digitare un numero o una scorciatoia e premere `Invio`. Al ritorno, il menu conserva la pagina e la selezione.

Dopo aver letto il risultato, premere `Invio` per tornare al menu. Se si eseguono più comandi, la pausa avviene solo alla fine. I comandi diretti e le sessioni con input o output reindirizzato saltano la pausa. Nei log vengono evidenziati errori e avvisi. Usare `NO_COLOR=1` per disattivare i colori.

Usare `P` per la panoramica, `A` per l’analisi guidata della sicurezza, `V` per verificare l’installazione, `/` per cercare, `L` per cambiare lingua e `?` per la guida. Usare `0` per tornare indietro e `/0` per annullare un modulo. Quando la lista occupa più pagine, usare `I` per tornare indietro e `A` per andare avanti. Cercando `Certbot`, ogni azione compare una sola volta.

Nella diagnostica, `C` mostra il catalogo completo. In un gruppo, digitare `1,3` per esaminare due comandi o `P 1` per aggiungere un preferito. Digitare `T` o `Tutti` per selezionare l’intero elenco filtrato.

Questi esempi mostrano dati locali, elencano controlli in sola lettura e simulano un aggiornamento Docker senza scaricare immagini. Aggiungere `--run` al modulo del server per eseguire i controlli in sola lettura.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

La creazione di backup, chiavi e certificati non richiede altre conferme. Le operazioni di routine propongono sì/no con “no” come valore predefinito. Eliminare backup, ripulire il journal o modificare gli accessi richiede `CONFIRM`. Con `./penguinops --no-confirms` si evita di digitare la parola per la sessione. Le domande sì/no rimangono attive. Rispondere con `sì` o `no`, oppure con `s` o `n`.

Prima di modificare SSH o il firewall, mantenere aperta la sessione e provare un secondo accesso con `sudo -v`. Dopo la modifica verificare nuovamente l’accesso. Entro cinque minuti digitare `CONFIRM` o rispondere sì con `--no-confirms` per mantenere le modifiche. In caso contrario lo strumento tenta il ripristino. Consultare `RESTORE.txt` per il ripristino manuale.

La procedura conserva i backup esistenti. `--dry-run-clean` crea i backup selezionati e simula la pulizia. `--clean` richiede l’eliminazione. Il ripristino di un container non annulla le scritture sui volumi.

[Guide dettagliate](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
