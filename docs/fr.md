# PenguinOps · Premiers pas

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

Après avoir [installé](../install/README.md) le paquet DEB ou RPM, lancez `penguinops --lang fr` depuis n’importe quel répertoire, y compris en SSH. Utilisez votre compte habituel. Pour les exemples suivants, ouvrez `/usr/share/penguinops`, le dossier de la version portable ou la racine du projet. Conservez toute l’arborescence.

```bash
export PO_LANG=fr
bash checks/selfcheck.sh
./penguinops
```

Sélectionnez une action marquée `[Indisponible]` pour voir les outils manquants. Dans le menu interactif, vous pouvez confirmer leur installation et reprendre l’action après une nouvelle vérification. La touche Entrée refuse l’installation, même avec `--no-confirms`. Les commandes directes et les menus redirigés indiquent seulement comment installer les dépendances manquantes.

La numérotation a changé. Utilisez `1` pour le diagnostic du serveur, `2` pour la sécurité et les accès, `3` pour les sauvegardes, `4` pour les conteneurs, `5` pour les certificats et les clés et `6` pour le shell. Vérifiez vos séquences de touches enregistrées. Les chemins `5 → 7` et `2 → 7` ouvrent le même générateur de clés SSH.

Parcourez les options et les raccourcis en bas du menu avec `↑` et `↓`. Appuyez sur `Entrée` pour sélectionner l’élément en surbrillance. Vous pouvez aussi saisir un numéro ou un raccourci et appuyer sur `Entrée`. Au retour, le menu conserve la page et la sélection.

Après avoir lu le résultat, appuyez sur `Entrée` pour revenir au menu. Un lot de commandes ne marque qu’une pause à la fin. Les commandes directes et les sessions avec entrée ou sortie redirigée ignorent cette pause. Les erreurs et les avertissements sont mis en évidence dans les journaux. Utilisez `NO_COLOR=1` pour désactiver les couleurs.

Utilisez `V` pour la vue d’ensemble, `A` pour l’audit de sécurité guidé, `I` pour vérifier l’installation, `/` pour chercher, `L` pour changer de langue et `?` pour l’aide. Utilisez `0` pour revenir et `/0` pour annuler un formulaire. Si la liste comporte plusieurs pages, `P` affiche la précédente et `S` la suivante. Une recherche sur `Certbot` affiche chaque action une seule fois.

Dans le diagnostic, `C` affiche le catalogue complet. Dans un groupe, tapez `1,3` pour examiner deux commandes ou `F 1` pour ajouter un favori. Tapez `T` ou `Tout` pour sélectionner toute la liste filtrée.

Ces exemples affichent les mesures locales, listent les contrôles en lecture seule et simulent une mise à jour Docker sans télécharger d’image. Ajoutez `--run` au module du serveur pour exécuter les contrôles en lecture seule.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

La création de sauvegardes, de clés ou de certificats ne demande aucune confirmation supplémentaire. Les opérations courantes proposent oui/non avec « non » par défaut. La suppression de sauvegardes, la purge du journal et les changements d’accès exigent `CONFIRM`. Avec `./penguinops --no-confirms`, la saisie de ce mot est facultative pour la session. Les questions oui/non restent actives. Répondez par `oui` ou `non`, ou simplement par `o` ou `n`.

Avant de modifier SSH ou le pare-feu, gardez la session ouverte et testez une autre connexion avec `sudo -v`. Vérifiez à nouveau l’accès après le changement. Pour conserver les modifications, saisissez `CONFIRM` ou répondez oui avec `--no-confirms` dans les cinq minutes. Sinon, l’outil tente une restauration. Consultez `RESTORE.txt` pour la restauration manuelle.

La routine conserve les sauvegardes existantes. `--dry-run-clean` crée les sauvegardes choisies et simule le nettoyage. `--clean` demande la suppression. Restaurer un conteneur n’annule pas les écritures dans les volumes.

[Guides détaillés](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
