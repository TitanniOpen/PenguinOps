# PenguinOps · Erste Schritte

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

Nach der [Installation](../install/README.md) des DEB- oder RPM-Pakets können Sie `penguinops --lang de` in jedem Verzeichnis starten, auch über SSH. Verwenden Sie Ihr normales Konto. Wechseln Sie für die folgenden Beispiele nach `/usr/share/penguinops`, in den entpackten Ordner oder ins Projektverzeichnis. Behalten Sie die Verzeichnisstruktur bei.

```bash
export PO_LANG=de
bash checks/selfcheck.sh
./penguinops
```

Wählen Sie eine mit `[Nicht verfügbar]` markierte Aktion, um die fehlenden Werkzeuge zu sehen. Im interaktiven Menü können Sie die Installation bestätigen. Nach erneuter Prüfung wird die Aktion fortgesetzt. Die Eingabetaste lehnt die Installation auch mit `--no-confirms` ab. Direkte Befehle und umgeleitete Menüs zeigen nur Installationshinweise an.

Die Menüpunkte wurden neu nummeriert. Mit `1` öffnen Sie die Serverdiagnose, mit `2` Sicherheit und Zugriff, mit `3` die Sicherungen, mit `4` die Container, mit `5` Zertifikate und Schlüssel und mit `6` die Shell-Umgebung. Prüfen Sie gespeicherte Tastenfolgen. Über `5 → 7` und `2 → 7` erreichen Sie denselben SSH-Schlüsselgenerator.

Mit `↑` und `↓` wechseln Sie zwischen den Menüpunkten und den Shortcuts in der Fußzeile. Die Eingabetaste öffnet den markierten Eintrag. Sie können auch eine Nummer oder ein Kürzel eingeben und mit der Eingabetaste bestätigen. Beim Zurückkehren bleiben Seite und Auswahl erhalten.

Nach dem Lesen des Ergebnisses kehren Sie mit der Eingabetaste zum Menü zurück. Bei mehreren Befehlen gibt es nur am Ende eine Pause. Bei direkten Befehlen und umgeleiteter Ein- oder Ausgabe entfällt sie. In Protokollen werden Fehler und Warnungen hervorgehoben. Mit `NO_COLOR=1` schalten Sie die Farben aus.

`U` öffnet die Systemübersicht, `P` die geführte Sicherheitsprüfung, `I` die Installationsprüfung, `/` die Suche, `S` die Sprachwahl und `?` die Hilfe. `0` führt zurück, `/0` bricht ein Formular ab. Bei mehreren Seiten blättern Sie mit `Z` zurück und mit `W` weiter. Bei der Suche nach `Certbot` erscheint jede Aktion nur einmal.

In der Diagnose zeigt `K` die Komplettliste. Geben Sie in einer Gruppe `1,3` für zwei Befehle oder `F 1` für einen Favoriten ein. Mit `A` oder `Alle` wählen Sie die gesamte gefilterte Liste aus.

Diese Beispiele zeigen lokale Messwerte, listen lesende Prüfungen auf und simulieren ein Docker-Update ohne Image-Download. Mit `--run` führen Sie die lesenden Prüfungen des Servermoduls aus.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

Für neue Sicherungen, Schlüssel und Zertifikate entfällt die zusätzliche Bestätigung. Bei Routineaufgaben ist „Nein“ voreingestellt. Das Löschen von Sicherungen, das Bereinigen des Journals und Änderungen am Zugriff erfordern `CONFIRM`. Mit `./penguinops --no-confirms` entfällt die Eingabe dieses Worts für die Sitzung. Ja/Nein-Fragen bleiben bestehen. Antworten Sie mit `ja` oder `nein` oder kurz mit `j` oder `n`.

Lassen Sie vor SSH- oder Firewall-Änderungen die Sitzung offen und testen Sie eine zweite Anmeldung mit `sudo -v`. Prüfen Sie danach den Zugriff erneut. Geben Sie innerhalb von fünf Minuten `CONFIRM` ein oder antworten Sie bei `--no-confirms` mit „Ja“. Andernfalls versucht das Programm, die Änderung rückgängig zu machen. Für die manuelle Wiederherstellung lesen Sie `RESTORE.txt`.

Bestehende Sicherungen bleiben standardmäßig erhalten. `--dry-run-clean` erstellt die gewählten Sicherungen und zeigt die geplante Bereinigung. `--clean` fordert die Löschung an. Eine Container-Wiederherstellung macht Schreibvorgänge auf Volumes nicht rückgängig.

[Weitere Anleitungen](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
