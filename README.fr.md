# Fwoosh

[Read in English](README.md)

App macOS (14 ou plus récent) pour faire le tri : caches, captures d'écran, gros fichiers, doublons, applications et explorateur de disque.

## Installer

1. Télécharge `Fwoosh.dmg` depuis la [dernière version](../../releases/latest) (Apple Silicon et Intel).
2. Ouvre-le et glisse Fwoosh dans Applications.
3. Lance Fwoosh. macOS la bloque la première fois, car l'app n'est pas signée avec un compte développeur Apple payant :
   Réglages Système > Confidentialité et sécurité, descends, puis clique sur **Ouvrir quand même**.

## Compiler et développer

- **Compiler** : `./build.sh`, puis ouvre `build/Fwoosh.app`
- **Créer le .dmg** : `./dmg.sh`
- **Vérifier le moteur** sur de faux fichiers : `swift run FwooshCheck`
- **Analyser ce Mac en lecture seule**, dans le terminal : `swift run FwooshCheck scan`
- **Essayer sur un dossier de démo** : `open --env FWOOSH_HOME=/chemin/du/dossier build/Fwoosh.app`
- **Modifier les bruitages** : change les notes dans `Support/sounds.swift`, puis relance `./build.sh`.

## Accès complet au disque

Réglages Système > Confidentialité et sécurité > Accès complet au disque : active Fwoosh, puis rouvre l'app.
Sans cet accès, la corbeille et les caches des apps de l'App Store restent invisibles.
macOS l'oublie à chaque nouvelle version ou recompilation : il faut alors retirer Fwoosh de la liste et l'ajouter à nouveau.

## Règles de sécurité

« Mettre à la corbeille » demande une confirmation et peut être annulé.
« Supprimer » efface définitivement, sans annulation, après Touch ID ou le mot de passe du Mac
(demandé par macOS à chaque fois : l'app ne voit jamais le mot de passe).
Chaque chemin est revérifié juste avant le déplacement (`Sources/FwooshCore/SafetyGuard.swift`).
Sont toujours refusés : fichiers système et apps Apple, trousseau, Mail, photothèque, fichiers cachés,
dossiers cloud (MEGA, Dropbox, Creative Cloud…) et liens symboliques.
Pour les doublons, le contenu est comparé à nouveau et une copie intacte est toujours gardée.
Dans les caches internes des apps, seuls des dossiers de cache connus sont vidés : sessions et réglages restent.
Dans l'explorateur, les dossiers principaux (Bureau, Documents, Bibliothèque…) et le système ne sont pas cochables.

Fwoosh supprime des fichiers et est fourni sans garantie : garde une sauvegarde.

## Licence

[MIT](LICENSE)
