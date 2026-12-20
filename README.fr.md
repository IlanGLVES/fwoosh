<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/banner.fr.dark.png"><img src="docs/banner.fr.png" alt="Fwoosh. Vois ce qui remplit ton Mac. Fais le tri." width="100%"></picture>
</p>

<p align="center"><a href="README.md">English</a> | <b>Français</b></p>

<p align="center">
  <a href="https://github.com/IlanGLVES/fwoosh/releases/latest/download/Fwoosh.dmg"><img src="docs/download.fr.png" alt="Télécharger Fwoosh pour Mac" width="315"></a>
</p>

<p align="center">
  <a href="https://github.com/IlanGLVES/fwoosh/releases/latest"><img src="https://img.shields.io/github/v/release/IlanGLVES/fwoosh?style=flat-square&label=version&labelColor=15171A&color=93B8FF" alt="version"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-86DDA8?style=flat-square&labelColor=15171A" alt="macOS 14+">
  <img src="https://img.shields.io/badge/pistage-aucun-FFD166?style=flat-square&labelColor=15171A" alt="Aucun pistage">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-gratuit%2C%20revente%20interdite-CDB0FF?style=flat-square&labelColor=15171A" alt="Gratuit, revente interdite"></a>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/overview-dark.png"><img src="docs/fr/overview-light.png" alt="Vue d'ensemble de Fwoosh : chaque tuile est aussi grande que la place qu'elle prend" width="880"></picture>
</p>

Fwoosh transforme ton disque en carte : **plus une tuile est grande, plus elle prend de place.** Lance l'analyse, regarde ce qui dépasse, puis décide de ce qui part. C'est une vraie app Mac, en français et en anglais, sans compte, sans abonnement et sans connexion à Internet.

## Explore tout le disque

Ouvre n'importe quel dossier et vois ce qui pèse le plus dedans, jusqu'au fichier. Coche au passage ce qui ne te sert plus.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/explorer-dark.png"><img src="docs/fr/explorer-light.png" alt="Explore tout le disque" width="880"></picture>
</p>

## Fais partir ce qui s'accumule

<table>
<tr>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/cleanup-dark.png"><img src="docs/fr/cleanup-light.png" alt="Nettoyage" width="100%"></picture>

### Nettoyage

Caches des apps, journaux, caches de développement, vieux installateurs, restes d'apps désinstallées et corbeille.

</td>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/apps-dark.png"><img src="docs/fr/apps-light.png" alt="Applications" width="100%"></picture>

### Applications

Désinstalle une app avec les fichiers qu'elle laisse. Trie par taille, ou par celles que tu utilises le moins.

</td>
</tr>
<tr>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/large-dark.png"><img src="docs/fr/large-light.png" alt="Gros fichiers" width="100%"></picture>

### Gros fichiers

Tous tes fichiers de plus de 50 Mo, du plus lourd au plus léger, avec la date de dernière utilisation ou modification.

</td>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/duplicates-dark.png"><img src="docs/fr/duplicates-light.png" alt="Doublons" width="100%"></picture>

### Doublons

Des fichiers au contenu strictement identique. Il reste toujours une copie intacte.

</td>
</tr>
</table>

### Captures d'écran

Toutes tes captures et tes enregistrements d'écran, rangés par mois. Un clic coche ceux de plus de 30 jours.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/fr/screenshots-dark.png"><img src="docs/fr/screenshots-light.png" alt="Captures d'écran rangées par mois" width="880"></picture>
</p>

<sub>Images faites avec des fichiers de démonstration. Les apps affichées sont fictives.</sub>

## Installer

1. Télécharge [`Fwoosh.dmg`](https://github.com/IlanGLVES/fwoosh/releases/latest/download/Fwoosh.dmg). Il fonctionne sur les Mac Apple Silicon et Intel.
2. Ouvre-le et glisse Fwoosh dans Applications.
3. Lance Fwoosh. macOS la bloque la première fois, car l'app n'est pas signée avec un compte développeur Apple payant. Va dans **Réglages Système > Confidentialité et sécurité**, descends, puis clique sur **Ouvrir quand même**.

<details>
<summary><b>Tout voir avec l'accès complet au disque</b></summary>

<br>

Sans cet accès, macOS cache la corbeille, les caches des apps de l'App Store et certains dossiers. Active Fwoosh dans Réglages Système > Confidentialité et sécurité > Accès complet au disque, puis rouvre l'app.

macOS oublie cette autorisation à chaque nouvelle version ou recompilation. Retire Fwoosh de la liste et ajoute-la à nouveau.

</details>

<details>
<summary><b>La compiler toi-même</b></summary>

<br>

Il te faut les outils en ligne de commande d'Apple (`xcode-select --install`), pas Xcode en entier.

```bash
git clone https://github.com/IlanGLVES/fwoosh.git
cd fwoosh
./build.sh
open build/Fwoosh.app
```

</details>

## Tu gardes la main

- **L'analyse ne change rien :** Fwoosh se contente de lire ton disque tant que tu n'as pas choisi quoi retirer.
- **Mettre à la corbeille :** demande une confirmation et peut être annulé.
- **Supprimer :** définitif. macOS demande Touch ID ou ton mot de passe à chaque fois, et Fwoosh ne voit jamais le mot de passe.
- **Toujours refusés :** fichiers système, apps Apple, trousseau, Mail, photothèques, dossiers cloud synchronisés et liens symboliques. Les fichiers cachés aussi, sauf les caches de développement connus et ce qui est déjà dans la corbeille.
- **Vérifié deux fois :** chaque chemin est revérifié juste avant d'être retiré. Les règles sont dans [`SafetyGuard.swift`](Sources/FwooshCore/SafetyGuard.swift).

Fwoosh supprime des fichiers et est fournie sans garantie. Garde une sauvegarde.

## Développement

| Commande | Ce qu'elle fait |
|---|---|
| `swift run FwooshCheck` | Teste le moteur sur de faux fichiers |
| `swift run FwooshCheck scan` | Analyse ce Mac sans rien modifier |
| `./dmg.sh` | Crée `build/Fwoosh.dmg` pour Apple Silicon et Intel |
| `open --env FWOOSH_HOME=/chemin/du/dossier build/Fwoosh.app` | Lance l'app sur un dossier de démo |

Les textes de l'interface s'écrivent `tr("English", "Français")`. Les bruitages, l'icône et tous les visuels sont générés par les scripts du dossier `Support`.

## Licence

Fwoosh est gratuite à la maison comme au travail, même sur tout un parc de Mac. Tu peux lire, modifier et partager le code.

**Tu ne peux pas la vendre**, ni telle quelle, ni sous un autre nom, ni dans un produit ou un service payant qui est pour l'essentiel Fwoosh.

Le texte complet est dans [LICENSE](LICENSE) (en anglais) : licence MIT avec la [Commons Clause](https://commonsclause.com/). Avec cette clause, le code est consultable, mais le projet n'est pas « open source » au sens strict. La version 1.0 est sortie sous simple licence MIT ; la clause s'applique à partir de la 1.0.1.
