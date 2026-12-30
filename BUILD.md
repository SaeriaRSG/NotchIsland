# Notch Island

App macOS native (Swift / SwiftUI, sans dépendance) qui fait disparaître l'encoche du MacBook :

- **Cinq styles pour l'encoche**, au choix dans les réglages :
  - *Dégradé horizontal* : noir contre l'encoche qui s'estompe vers les côtés (Jusqu'où, Zone pleine, Échelle du fondu, Opacité, avec aperçu).
  - *Dégradé vertical* : noir en haut de l'écran qui s'estompe vers le bas, avec les mêmes réglages.
  - *Bord d'écran virtuel* : barre de menus noire pleine et coins arrondis dessous (rayon réglable).
  - *Verre fumé* : bande floutée sombre (teinte réglable), uniforme ou en dégradé vertical dans un sens ou dans l'autre.
  - *Encoche fondue* : arrondis concaves qui raccordent l'encoche à la barre (taille réglable).
  Les fonds (dégradés, bord, verre) s'effacent pendant Mission Control comme les icônes de la barre de menus.
- **Infos au repos**, pour tous les styles : à gauche et à droite de l'encoche, au choix heure, date, batterie, prochaine réunion, processeur, mémoire, météo ou nombre de rappels du jour.
- **Dynamic Island** posée exactement sur l'encoche, invisible au repos, qui s'anime quand il se passe quelque chose :
  - **Média**, façon iPhone : pochette (ou icône de l'app, ex. Chrome pour YouTube) et barres animées teintées par la pochette en mode compact ; grande pochette, titre, artiste, progression avec temps restant et commandes ⏮ ⏯ ⏭ en mode étendu.
  - **Vidéo déjà à l'écran** (page de la vidéo au premier plan ou plein écran) : la pilule de lecture s'efface, puis revient quand on change d'onglet ou d'app (réglable).
  - **Caméra / micro** : simples points vert / orange au bord de l'île (ils ne délogent jamais une activité) ; nom de l'app qui utilise le micro dans le panneau étendu (macOS 14.4+).
  - **Batterie** : animation de 3 s au branchement du chargeur, pourcentage dans le panneau étendu.
  - **Minuteur et chronomètre** : préréglages 1 / 5 / 10 / 25 min, anneau de progression, pause, son et vibration à la fin.
  - **Deux activités à la fois** : la plus importante dans la pilule, la seconde dans une bulle ronde à droite, comme sur iPhone.
  - **AirPods** : animation de connexion avec la batterie de chaque écouteur et du boîtier.
  - **Volume et luminosité** dans l'île, avec option pour remplacer la bulle de macOS (Accessibilité).
  - **Batterie faible** : alerte à 20 % et 10 %.
  - **Prochaine réunion** du Calendrier : compte à rebours et bouton Rejoindre (Teams, Zoom, Meet…).
  - **Étagère de fichiers** : glisser des fichiers sur l'encoche, les ressortir, les envoyer par AirDrop.
  - **Déverrouillage**, **mode Concentration** (Accès complet au disque) et **enregistrement d'écran** macOS.
  - **Téléchargements** en cours (Safari, Chrome, Edge, Firefox…) : quantité reçue et débit, puis alerte « Terminé » qui montre le fichier dans le Finder.
  - **Batterie chargée** : alerte quand la batterie atteint 100 % sur secteur.
  - **Rappels du jour** : le plus urgent dans le panneau étendu, à cocher sans ouvrir Rappels.
  - **Barre de recherche** (désactivable) : en haut de l'île ouverte, pour lancer une app ou ouvrir un fichier. Le raccourci clavier de l'île y place le curseur ; ↑ ↓ pour choisir, Retour pour ouvrir, Échap pour fermer. L'île se resserre autour des résultats et réagit à chaque frappe.
  - **Historique du presse-papiers** (désactivé par défaut) : les 5 derniers textes copiés, à recopier d'un clic ; gardé en mémoire seulement, mots de passe ignorés.
  - **Météo** de la ville choisie (Open-Meteo, sans compte ni localisation).
  - **Notifications** de Messages, Mail, Slack, WhatsApp, Teams… (ou de toutes les apps) : icône et expéditeur dans la pilule, message dans le panneau, aperçu optionnel. Nécessite l'Accès complet au disque (lecture de la base du Centre de notifications, format non officiel).
  - **Couper le micro** pendant un appel, pour toutes les apps (FaceTime, Teams, Zoom…) ; réactivé automatiquement à la fin de l'appel.
  - **Chaleur** : alerte quand le Mac passe en surchauffe. **Disque** : alerte sous un seuil d'espace libre (10 % par défaut).
  - **Rester éveillé** : empêche la mise en veille de l'écran 15 min, 30 min, 1 h, 2 h ou indéfiniment, avec le temps restant dans l'île. Option **Continuer capot fermé** : le Mac ne s'endort plus quand on rabat l'écran (téléchargements, calculs, musique), jusqu'à l'arrêt du mode ; attention à la chaleur dans un sac.
  - **Clic court** sur la pilule ou la bulle : ouvre l'app de l'activité (Spotify, Chrome, Teams…). **Appui long** : déploie l'île.
- Agrandissement au **survol** (délai réglable), au clic ou au **raccourci clavier** global (⌥⌘N par défaut, modifiable), retour haptique sur trackpad.
- **Sens des dégradés inversable** : noir vers les bords et transparent près de l'encoche (horizontal), ou transparent en haut et noir en bas (vertical). L'île noire continue de cacher l'encoche.
- **Mises à jour automatiques** (onglet Général → À propos, ou menu de la barre de menus) : recherche quotidienne, puis « Installer et relancer » télécharge la nouvelle version, vérifie qu'elle est signée par le même certificat, remplace l'app et la relance. L'adresse consultée est la clé `NIUpdateFeedURL` de `Resources/Info.plist` (dernière release GitHub ou fichier `latest.json`).
- **Thèmes** : une **matière** (Noir mat, Verre dépoli — matières standard d'Apple en quatre épaisseurs — ou Liquid Glass — vraie lentille de verre à partir de macOS 26 : nette au centre, elle déforme l'image sur ses bords ; imitée avant) et une **couleur** facultative (Rubis, Ambre, Citron vert, Menthe, Océan, Indigo, Orchidée, Aurore, Crépuscule, Graphite, accent du système, pochette en cours, ou dégradé personnalisé à deux couleurs). Réglages : force de la couleur, transparence du verre (du dépoli complet à la vitre presque nue), teinte sombre du verre, contour lumineux et hauteur de son fondu vers le haut, hauteur et largeur du fondu vers le noir, application au fond de la barre de menus, et option pour garder l'île noire tant qu'elle est repliée (le thème n'apparaît qu'à l'ouverture). Autour de l'encoche l'île reste toujours noire : couleur, verre et contour ne naissent qu'en s'en éloignant, et au repos l'île est entièrement noire.
- Réglages en cinq onglets, un par sujet : Encoche (l'île, ses infos au repos, son ouverture, le raccourci), Fond (style et réglages du fond de la barre de menus), Thème (avec aperçu en direct), Widgets (ce que l'île affiche), Général. À l'installation, le fond est un dégradé vertical limité à la hauteur de la barre de menus, placé derrière les fenêtres.
- Item dans la barre de menus : activer / désactiver le fond ou l'île, thème, rester éveillé, réglages, quitter.
- Option multi-écrans (sur un écran externe, l'île au repos est invisible : pas de fausse encoche).
- Écran sans encoche (téléviseur, moniteur) : l'île reste cachée, même pendant une lecture ou un téléchargement, pour ne pas recouvrir un jeu ou un film en plein écran. Elle sort quand la souris vient se plaquer contre le haut de l'écran, au centre, et se range en la quittant. Le volume et la luminosité s'affichent toujours. Réglage « Cacher l'île sur les écrans sans encoche » (onglet Général, activé par défaut).
- Lancement à l'ouverture de session.
- Interface en **français ou anglais** (langue du système par défaut, modifiable dans Réglages → Général).

## Prérequis

- macOS 13 Ventura ou plus récent (pensé pour les Mac à encoche, fonctionne aussi sans).
- Xcode ou les Command Line Tools (`xcode-select --install`) pour avoir `swift`.

## Compiler et installer

```bash
git clone https://github.com/SaeriaRSG/NotchIsland.git
cd NotchIsland
./build.sh --install
```

L'app est assemblée dans `build/Notch Island.app`, signée, copiée dans `/Applications` puis lancée. Les réglages s'ouvrent au premier lancement.

- **Garder les autorisations** : lance une fois `Tools/creer-certificat.sh`. Il crée un certificat local « Notch Island Dev » dans le trousseau ; `build.sh` signe alors avec lui au lieu de la signature ad hoc, et macOS n'oublie plus l'Accessibilité, le Calendrier, etc. à chaque compilation.
- **Intel + Apple Silicon** : `./build.sh --universal` (combinable avec `--install` et `--dmg`).
- **Tests** : `./test.sh`.
- **Publier une version** : `./release.sh 1.3.0 "notes"` met à jour le numéro, construit le `.dmg` universel signé et `build/latest.json`, crée le commit et l'étiquette Git, et publie sur GitHub si `gh` est installé et le dépôt relié à GitHub. Garde (et sauvegarde) le certificat « Notch Island Dev » : sans lui, les apps installées refuseront les mises à jour.

Pour développer dans Xcode : `open Package.swift`, puis lancer le schéma *NotchIsland*.

### Premier lancement

- L'app n'est pas notariée : si Gatekeeper bloque, clic droit → **Ouvrir**, ou *Réglages Système → Confidentialité et sécurité → Ouvrir quand même*.
- Au premier contrôle de Musique ou Spotify, macOS demande l'autorisation **Automatisation** : accepter.
- Aucune autorisation caméra / micro n'est demandée : l'app lit seulement l'état « en cours d'utilisation » des périphériques, jamais leur flux.

## Architecture

| Fichier | Rôle |
|---|---|
| `NotchIslandApp.swift` | Point d'entrée (app agent, pas d'icône dans le Dock) |
| `AppDelegate.swift` | Item de barre de menus, fenêtre de réglages, un `ScreenController` par écran |
| `ScreenController.swift` | Fenêtres du dégradé et de l'île, suivi de la souris (clics traversants hors de l'île) |
| `NotchGeometry.swift` | Taille de l'encoche (`safeAreaInsets` + `auxiliaryTopLeft/RightArea`) |
| `BackdropView.swift` / `GradientView.swift` | Fonds de barre de menus : dégradé, bord d'écran virtuel, verre fumé |
| `IslandModel.swift` / `IslandView.swift` | États repos / compact / étendu, forme de l'encoche animée, widgets |
| `MediaMonitor.swift` + `Adapter/` | Lecture en cours (pont MediaRemote via perl, repli Musique / Spotify) |
| `MediaVisibilityMonitor.swift` | Masque la pilule quand la vidéo est déjà à l'écran |
| `PrivacyMonitor.swift` | Caméra (CoreMediaIO), micro (CoreAudio) et app de l'appel |
| `TimerModel.swift` | Minuteur et chronomètre |
| `SystemHUDMonitor.swift` | Volume / luminosité, interception des touches |
| `AirPodsMonitor.swift` | Connexion et batterie des écouteurs |
| `CalendarMonitor.swift` | Prochaine réunion et lien de visio |
| `ShelfModel.swift` | Étagère de fichiers et AirDrop |
| `SystemStatusMonitor.swift` | Déverrouillage, Concentration, enregistrement d'écran |
| `BatteryMonitor.swift` | Batterie (IOKit) |
| `SystemMetricsMonitor.swift` | Processeur et mémoire |
| `SettingsView.swift` | Fenêtre de réglages |

## Limites connues

- **Média** : depuis macOS 15.4, Apple réserve la lecture en cours (framework privé MediaRemote) à ses propres binaires. L'app lance donc un petit pont (`Adapter/`, même principe que [`mediaremote-adapter`](https://github.com/ungive/mediaremote-adapter)) chargé dans `/usr/bin/perl`, ce qui fait remonter YouTube, Safari, Chrome, Spotify, Deezer, etc. Si Apple ferme cette porte, l'app se replie automatiquement sur Musique et Spotify.
- La position de lecture de Musique est relue à chaque changement d'état (pause, piste) ; une avance manuelle dans la piste se corrige au prochain changement.
- Les menus de l'app active et les icônes de la barre de menus restent affichés par-dessus le dégradé.

## Idées pour la suite

Raccourci clavier entièrement personnalisable, avancement en % des téléchargements Safari.

## Licence

Le code source de Notch Island est **disponible**, sous licence [PolyForm Noncommercial 1.0.0](LICENSE.md) :

- vous pouvez le lire, l'utiliser pour vous, le modifier et partager vos modifications, tant que ce n'est pas à des fins commerciales ;
- **tout usage commercial est interdit** : ni vente, ni intégration dans un produit ou un service payant ;
- toute copie doit garder la licence et la mention « Copyright 2026 SaeriaRSG ».

Ce n'est pas une licence open source au sens de l'OSI : on parle de code « source available ». Le nom et l'icône de Notch Island ne sont pas couverts par la licence.
