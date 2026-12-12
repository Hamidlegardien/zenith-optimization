# ZENITH OPTIMIZATION — Plan de projet pour Claude Code

> **Comment l'utiliser :** colle ce fichier à la racine d'un dossier vide sous le nom `PLAN.md`, ouvre Claude Code dedans, et écris :
> « Lis PLAN.md en entier, passe en plan mode, propose-moi l'architecture et le découpage en phases, puis attaque la Phase 1. »

---

## 0. Rôle et objectif

Tu es un développeur senior spécialisé en PowerShell, WPF et administration Windows. Tu vas construire **Zenith Optimization** (nom court : Zenith), un utilitaire d'optimisation pour **Windows 10 (22H2) et Windows 11 (23H2 / 24H2 / 25H2)**, dans l'esprit de **Chris Titus Tech WinUtil**, **Raphire Win11Debloat**, **O&O ShutUp10++** et **Sophia Script**, mais avec une interface plus claire et un vrai système d'annulation.

C'est un **gros projet** : structure-le proprement, en modules, avec des fichiers de config JSON, des tests et une CI. Ne fais pas tout dans un seul fichier de 10 000 lignes.

**Slogan :** « Windows, à son meilleur niveau. »

### Règles non négociables
1. **Sécurité d'abord** : point de restauration automatique avant la première modification, sauvegarde de chaque clé de registre touchée, et chaque tweak a une fonction `Undo`.
2. **Rien d'irréversible sans confirmation explicite** (suppression d'Edge, de OneDrive, du Store…), avec un avertissement clair.
3. **Détection de l'OS** : chaque tweak déclare sur quelles versions il marche (`"os": ["10","11"]`, `"minBuild": 22621`). Les tweaks incompatibles sont masqués ou grisés.
4. **Pas d'activation illégale** : l'app n'inclut aucun contournement de licence (pas de KMS piraté, pas de MAS, pas de HWID). Elle affiche juste l'état d'activation et ouvre les paramètres officiels (voir module 9).
5. Si tu t'inspires du code de WinUtil (MIT) ou Win11Debloat (MIT), **respecte les licences** et crédite-les dans `CREDITS.md`.
6. Tout le texte de l'interface passe par des fichiers de langue (voir section 4bis) : aucune chaîne de caractères en dur dans le code ou le XAML.

---

## 1. Stack technique

| Élément | Choix | Pourquoi |
|---|---|---|
| Langage | **PowerShell 5.1** (compatible 7.x) | Présent sur tous les Windows, permet le lancement `irm \| iex` |
| Interface | **WPF via XAML** chargé depuis PowerShell | Comme WinUtil, aucun runtime à installer |
| Données | Fichiers **JSON** (apps, tweaks, DNS, Office, presets) | Facile à maintenir et à étendre |
| Build | Script `Compile.ps1` qui fusionne tous les modules + XAML + JSON en **un seul `zenith.ps1`** | Indispensable pour le lancement en une ligne |
| Version .exe (optionnelle) | `ps2exe` en Phase 6 | Pour ceux qui préfèrent un exécutable |
| Tests | **Pester 5** + **PSScriptAnalyzer** | Qualité et non-régression |
| CI/CD | **GitHub Actions** : lint → tests → compile → GitHub Release | Chaque tag `v*` publie `zenith.ps1` |
| Distribution | Domaine court qui redirige vers la dernière release | Ex. `irm https://zenith.mondomaine.tld \| iex` |

### Lancement en une ligne (comme Christitus)
```powershell
irm https://zenith.mondomaine.tld | iex
```
- Le script vérifie qu'il est en **administrateur**, sinon il se relance tout seul en élevé (`Start-Process powershell -Verb RunAs`), en gardant la même source.
- Il vérifie la version PowerShell, l'architecture (x64 / ARM64), et que `winget` est présent (sinon propose de l'installer via App Installer).
- Rien n'est installé de façon permanente : l'app tourne en mémoire, ses logs et backups vont dans `%LOCALAPPDATA%\Zenith\`.
- Prévoir aussi une branche `dev` : `irm https://zenith.mondomaine.tld/dev | iex`.

---

## 2. Arborescence du dépôt

```
zenith/
├─ PLAN.md
├─ README.md / CREDITS.md / LICENSE / CHANGELOG.md
├─ Compile.ps1                 # fusionne tout en zenith.ps1
├─ scripts/
│  ├─ main.ps1                 # point d'entrée, élévation, chargement UI
│  └─ start.ps1
├─ functions/
│  ├─ core/                    # Logger, Backup, RestorePoint, OSDetect, Elevation, I18n, Config
│  ├─ tweaks/                  # Invoke-ZTweak / Undo-ZTweak, moteur générique
│  ├─ apps/                    # winget / chocolatey, install/upgrade/uninstall
│  ├─ network/                 # DNS, DoH, Wake-on-LAN, reset réseau
│  ├─ office/                  # génération XML ODT + installation
│  ├─ power/                   # plans d'alimentation, core parking
│  ├─ updates/                 # politiques Windows Update
│  ├─ features/                # fonctionnalités Windows optionnelles
│  ├─ tools/                   # SFC, DISM, nettoyage, réparations
│  └─ ui/                      # handlers WPF, navigation, toasts
├─ xaml/
│  ├─ MainWindow.xaml
│  └─ pages/*.xaml
├─ config/
│  ├─ applications.json
│  ├─ tweaks.json
│  ├─ appx.json                # liste des apps préinstallées à retirer
│  ├─ dns.json
│  ├─ office.json
│  ├─ features.json
│  ├─ presets/*.json           # Gamer, Bureau, Portable, Minimal, Max Debloat
│  ├─ office-languages.json    # toutes les langues Office (code culture + nom natif)
│  └─ lang/fr.json, en.json, ar.json, es.json, de.json, … (voir 4bis)
├─ assets/logo.svg, logo.ico, logo.png
├─ tests/*.Tests.ps1
└─ .github/workflows/ci.yml, release.yml
```

---

## 3. Format des tweaks (`tweaks.json`)

Chaque tweak est **déclaratif** pour que le moteur puisse l'appliquer, l'annuler et le détecter automatiquement :

```json
{
  "id": "ZT_DisableTelemetry",
  "category": "privacy",
  "level": "basic",                  // basic | advanced | expert
  "risk": "low",                     // low | medium | high
  "os": ["10", "11"],
  "minBuild": 19045,
  "title": "tweak.telemetry.title",  // clé de traduction
  "description": "tweak.telemetry.desc",
  "registry": [
    { "path": "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\DataCollection",
      "name": "AllowTelemetry", "type": "DWord", "value": 0, "originalValue": "<RemoveEntry>" }
  ],
  "services": [ { "name": "DiagTrack", "startupType": "Disabled", "originalType": "Automatic" } ],
  "scheduledTasks": [ { "path": "\\Microsoft\\Windows\\Application Experience\\Microsoft Compatibility Appraiser", "state": "Disabled" } ],
  "invokeScript": [],
  "undoScript": [],
  "requiresReboot": false,
  "requiresExplorerRestart": false
}
```

Le moteur doit :
- **Détecter l'état actuel** de chaque tweak (appliqué / non appliqué / partiel) et l'afficher avec un badge.
- **Sauvegarder** la valeur d'origine dans `%LOCALAPPDATA%\Zenith\backup\<date>.json` avant de modifier.
- Proposer **« Tout annuler depuis la dernière session »**.
- Regrouper les redémarrages (Explorer / PC) et proposer à la fin : « 3 changements demandent un redémarrage ».

---

## 4. Interface

### Style
Simple, propre, inspiré de **Fluent / Paramètres de Windows 11** : pas de dégradés violets, pas de néons, pas d'effets gadgets. Police **Segoe UI Variable**, coins arrondis légers (6–8 px), espacements réguliers. Thème **clair / sombre** qui suit Windows par défaut, couleur d'accent : l'ambre du logo (`#F5A524`) sur fond ardoise (`#0F172A` en sombre).

### Disposition
- **Barre latérale gauche** : Accueil · Applications · Debloat · Optimisations · Performance · Réseau · Office · Fonctionnalités · Mises à jour · Outils · Profils · Journal · Paramètres.
- **En haut** : recherche globale (cherche dans les apps ET les tweaks), sélecteur **Basique / Avancé**, bouton thème, langue.
- **En bas (barre fixe)** : compteur « 12 changements sélectionnés », boutons **Appliquer**, **Annuler la sélection**, **Revenir en arrière**, barre de progression + texte de l'étape en cours.
- L'UI ne doit **jamais geler** : toutes les actions longues tournent dans un **runspace** séparé, avec mise à jour de la progression via le Dispatcher.
- **Notifications** : toasts dans l'app + notification Windows en fin de tâche.

### Mode Basique vs Avancé
- **Basique** : une page par grande action, des cartes avec interrupteurs, seulement les tweaks `level: basic` et `risk: low`. Un gros bouton **« Optimisation recommandée en 1 clic »** (point de restauration + preset Recommandé). Textes courts et rassurants.
- **Avancé** : tout s'affiche, y compris `advanced` et `expert`, avec badges de risque (vert / orange / rouge), détails techniques (clé de registre, service, commande exacte) dépliables, import/export de configurations, mode « aperçu » (dry-run) qui liste ce qui va changer sans rien appliquer.

### 4bis — Langues de l'interface
- **Détection automatique** de la langue de Windows au premier lancement (`Get-Culture` / `Get-WinUserLanguageList`), avec repli sur l'anglais. Sélecteur de langue en haut à droite, choix mémorisé dans `%LOCALAPPDATA%\Zenith\settings.json`.
- **Langues complètes dès la v1 (traduites et relues)** : Français (par défaut), English, العربية.
- **Langues à fournir ensuite** (même clés JSON, traduction à faire, marquées « bêta » dans le sélecteur tant qu'elles ne sont pas relues) : Español, Deutsch, Italiano, Português (BR), Nederlands, Polski, Türkçe, Русский, Українська, 中文 (简体), 中文 (繁體), 日本語, 한국어, हिन्दी, Bahasa Indonesia, Tiếng Việt, ไทย, فارسی, עברית, Română, Čeština, Magyar, Ελληνικά, Svenska, Dansk, Norsk, Suomi.
- **Arabe, persan, hébreu = RTL** : passer `FlowDirection="RightToLeft"` sur la fenêtre, inverser la barre latérale à droite, vérifier que les icônes directionnelles (flèches, chevrons) sont retournées, et que les commandes / chemins techniques restent en LTR.
- Police : Segoe UI Variable pour le latin, **Segoe UI** pour l'arabe et l'hébreu, Microsoft YaHei / Yu Gothic / Malgun Gothic pour le chinois, japonais et coréen.
- Un script `tools/Check-Translations.ps1` liste les clés manquantes par langue (lancé dans la CI). Toute clé absente s'affiche en anglais, jamais vide.
- Les noms d'apps, de produits Office et les commandes ne sont pas traduits.

### Page Accueil (tableau de bord)
- Infos système : CPU, GPU, RAM, disques (SSD/HDD, espace libre), version et build de Windows, TPM / Secure Boot, uptime.
- **État d'activation Windows** (lecture seule, voir module 9).
- Plan d'alimentation actif, DNS actuel, nombre d'apps au démarrage, espace récupérable estimé.
- Raccourcis : « Optimisation 1 clic », « Installer mes apps », « Nettoyer ».

---

## 5. Modules fonctionnels

### Module 1 — Installateur d'applications (comme WinUtil)
- Moteur **winget** en priorité, **Chocolatey** en secours (installé à la demande).
- Catégories, recherche, cases à cocher, boutons **Installer / Mettre à jour / Désinstaller / Tout mettre à jour**.
- Indicateur « déjà installé » (via `winget list`).
- **Export / import** de la sélection en JSON (pour réinstaller un PC en 2 minutes).
- Installations en file d'attente avec statut par app (en attente / en cours / OK / erreur + log).

Liste de départ dans `applications.json` (ID winget à vérifier par toi) :

| Catégorie | Applications |
|---|---|
| Navigateurs | **Brave**, Firefox, Chrome, LibreWolf, Opera GX, Vivaldi, Zen Browser |
| Utilitaires | **Revo Uninstaller**, 7-Zip, NanaZip, PowerToys, Everything, ShareX, Flameshot, WizTree, TreeSize Free, Bulk Crap Uninstaller, Rufus, Ventoy, AutoHotkey, Files |
| Sécurité | **Malwarebytes**, Bitwarden, KeePassXC, Proton VPN, Simplewall, Glasswire |
| Communication | Discord, Telegram, WhatsApp, Signal, Zoom, Teams, Slack, Thunderbird |
| Dev | VS Code, VSCodium, Git, GitHub Desktop, Node.js LTS, Python 3, Windows Terminal, PowerShell 7, Docker Desktop, Notepad++, JetBrains Toolbox, Postman, WinSCP, PuTTY, FileZilla |
| Gaming | Steam, Epic Games, GOG Galaxy, EA App, Ubisoft Connect, Battle.net, Prism Launcher, MSI Afterburner, RTSS, HWiNFO, CPU-Z, GPU-Z, Parsec |
| Multimédia | VLC, MPC-HC, Spotify, OBS Studio, Audacity, HandBrake, GIMP, Krita, Paint.NET, Blender, foobar2000, K-Lite Codec Pack |
| Bureautique | LibreOffice, OnlyOffice, SumatraPDF, Obsidian, Notion |
| Runtimes | Visual C++ 2015-2022 (x64/x86), .NET Desktop Runtime 8/9, DirectX, Java (Temurin) |
| Réseau | Tailscale, ZeroTier, Wireshark, Advanced IP Scanner, AnyDesk, RustDesk |

### Module 2 — Debloat (Win11Debloat + WinUtil + Sophia)
**Applications préinstallées (`appx.json`)**, chacune avec case à cocher et catégorie :
- Pub / jeux : Candy Crush, Spotify préinstallé, TikTok, Instagram, Disney+, LinkedIn, Solitaire, etc.
- Microsoft : Clipchamp, Actualités, Météo, Bing Search, Get Help, Astuces, Feedback Hub, Cartes, Contacts, Courrier et Calendrier, nouvel Outlook, Teams perso, Power Automate, 3D Viewer, Paint 3D, Mixed Reality, Skype, Cortana, Your Phone / Phone Link, Family, Quick Assist.
- Optionnels (décochés par défaut) : apps Xbox (avertir que ça casse Game Pass), OneNote, Lecteur multimédia.
- **Liste protégée** jamais retirée : Microsoft Store, Calculatrice, Photos, Bloc-notes, Terminal, App Installer (winget), Lecteur de capture.
- Option « empêcher la réinstallation » (désinstaller pour tous les utilisateurs + retirer le provisionnement).

**Composants Windows 11** : Copilot, **Recall**, Widgets, Chat/Teams sur la barre des tâches, suggestions et pubs du menu Démarrer, Bing dans la recherche, contenu « à la une » de l'écran de verrouillage, pubs dans l'Explorateur, notifications de suggestions, « Terminer l'installation de votre appareil », Edge : désactiver le préchargement / pubs / sidebar (la **suppression d'Edge** est en mode expert avec avertissement rouge).

**OneDrive** : désactiver au démarrage (basique) ou désinstaller proprement en remettant les dossiers utilisateur à leur emplacement local (avancé).

### Module 3 — Confidentialité
Télémétrie (+ services DiagTrack, dmwappushservice), historique d'activité, ID publicitaire, localisation, diagnostics personnalisés, envoi d'échantillons de saisie, reconnaissance vocale en ligne, accès des apps (caméra, micro, contacts…) en avancé, tâches planifiées de télémétrie (CEIP, Compatibility Appraiser, ProgramDataUpdater), télémétrie Office, télémétrie PowerShell 7, télémétrie NVIDIA (si GPU NVIDIA détecté), Wi-Fi Sense, rapports d'erreurs Windows.

### Module 4 — Personnalisation et confort
- **Thème sombre** (apps + système) / clair, couleur d'accent, transparence on/off.
- Barre des tâches alignée à gauche, masquer recherche / vue des tâches / widgets, **« Fin de tâche » dans le clic droit de la barre des tâches**.
- **Ancien menu contextuel** (clic droit complet) sur Windows 11.
- Explorateur : afficher extensions, fichiers cachés, ouvrir sur « Ce PC », retirer Accueil et Galerie, désactiver dossiers récents/fréquents.
- Désactiver les touches rémanentes, **accélération de la souris** off, Verr. Num au démarrage, ouverture de session détaillée (verbose), démarrage sans animation.
- Effets visuels optimisés pour les performances (en gardant le lissage des polices).
- Fond d'écran / écran de verrouillage sans pubs.

### Module 5 — Performance
- **Ultimate Performance** : `powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61` puis activation, avec bouton pour revenir au plan Équilibré et supprimer le plan créé.
- **Unpark CPU (désactiver le core parking)** : `CPMINCORES` à 100 % sur le plan actif (secteur), avec option batterie séparée pour les portables.
- État minimal du processeur, désactiver le Power Throttling, désactiver USB selective suspend et PCIe Link State Power Management (avancé).
- **Mode Jeu**, **GPU Hardware-Accelerated Scheduling** (HAGS), Game DVR / Xbox Game Bar capture off, optimisations plein écran (avancé).
- MMCSS : `SystemResponsiveness = 0` et `NetworkThrottlingIndex = 0xFFFFFFFF` (avancé), priorité GPU/CPU des jeux.
- Hibernation off (libère hiberfil.sys) — **sauf** si l'utilisateur veut le Wake-on-LAN ou l'hibernation sur portable, prévenir.
- Démarrage rapide (Fast Startup) on/off avec explication.
- SysMain, indexation Windows Search : on/off selon SSD/HDD détecté.
- NTFS : désactiver la mise à jour « dernier accès », 8.3 names off (expert).
- Compression mémoire on/off (avancé, suggérer seulement si ≥ 32 Go RAM).
- **Services en manuel** : liste type WinUtil (services passés de Automatique à Manuel, jamais Désactivé, pour rester réversible).
- Gestionnaire de **démarrage** : liste des apps au démarrage avec activer/désactiver.
- Mode **« Gaming session »** : bouton qui ferme les processus inutiles et applique les réglages temporairement, puis restaure tout.

### Module 6 — Réseau
- **DNS rapides en 1 clic** (`dns.json`) sur tous les adaptateurs actifs, IPv4 **et** IPv6 :
  - Cloudflare `1.1.1.1 / 1.0.0.1` (+ IPv6 `2606:4700:4700::1111 / ::1001`)
  - Cloudflare Malware `1.1.1.2 / 1.0.0.2`, Cloudflare Family `1.1.1.3 / 1.0.0.3`
  - Google `8.8.8.8 / 8.8.4.4`, Quad9 `9.9.9.9 / 149.112.112.112`, AdGuard `94.140.14.14 / 94.140.15.15`
  - Personnalisé, et **« Revenir au DNS automatique (DHCP) »**
  - Option **DNS over HTTPS** sur Windows 11 (enregistrer le template DoH et l'activer).
  - Petit **test de latence** des DNS pour recommander le plus rapide depuis la connexion de l'utilisateur.
- Vider le cache DNS, **reset réseau** (winsock, IP, pare-feu en option) avec confirmation.
- Désactiver l'algorithme de Nagle (avancé, jeux), Teredo, préférence IPv4 vs IPv6 (avancé), Delivery Optimization P2P off.
- **Wake-on-LAN** :
  - Activer sur la carte Ethernet : propriétés avancées « Wake on Magic Packet » / « Wake on Pattern Match », gestion de l'alimentation « Autoriser ce périphérique à sortir l'ordinateur du mode veille », `powercfg -deviceenablewake`.
  - Proposer de désactiver le **démarrage rapide** (sinon le WoL depuis l'arrêt complet échoue souvent).
  - Afficher l'**adresse MAC** et l'IP locale avec un bouton Copier.
  - **Notification obligatoire après activation** : « Wake-on-LAN activé dans Windows. Pense à l'activer aussi dans le BIOS/UEFI : cherche *Wake on LAN*, *Power On By PCI-E/PCI*, *Resume by LAN*, et désactive *ErP / EuP Ready* et *Deep Sleep*. » + bouton **« Redémarrer dans le BIOS »** (`shutdown /r /fw /t 0`, avec confirmation).
  - Bouton « Tester » : envoyer un magic packet à une MAC saisie (utile pour réveiller un autre PC du réseau).

### Module 7 — Office (installation officielle Click-to-Run / ODT)
Deux méthodes, au choix dans l'UI :

**A. Installation rapide (bootstrapper officiel Microsoft)** — télécharge le `setup.exe` Click-to-Run depuis `c2rsetup.officeapps.live.com` avec le produit, l'architecture et la langue choisis, puis le lance. Modèle d'URL :
```
https://c2rsetup.officeapps.live.com/c2r/download.aspx?ProductreleaseID={PRODUCT}&platform={x64|x86}&language={LANG}&version=O16GA
```
**B. Installation personnalisée (Office Deployment Tool)** — génère un `configuration.xml` (applis exclues, plusieurs langues, canal, suppression des anciennes versions) et lance `setup.exe /configure`. C'est le mode par défaut en Avancé.

**Option image ISO/IMG** : pour les produits qui en ont une, proposer de télécharger l'image hors ligne depuis `officecdn.microsoft.com` (utile pour installer sur plusieurs PC). Modèle :
```
https://officecdn.microsoft.com/db/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/media/{LANG}/{PRODUCT}.img
```
Vérifier la disponibilité de l'URL (requête HEAD) avant d'afficher le bouton ; si elle échoue pour une langue, le masquer.

**Produits (`office.json`)** — liste fournie :

| ProductReleaseID | Applications incluses | x64 | x86 | Image .img |
|---|---|---|---|---|
| `O365ProPlusRetail` | Access, Excel, Lync, OneNote, Outlook, PowerPoint, Publisher, Word, OneDrive | ✅ | ✅ | ✅ |
| `O365AppsBasicRetail` | Excel, OneNote, PowerPoint, Word, OneDrive | ✅ | ✅ | ❌ |
| `O365BusinessRetail` | Access, Excel, Lync, OneNote, Outlook, PowerPoint, Publisher, Word, OneDrive | ✅ | ✅ | ✅ |
| `O365EduCloudRetail` | Excel, OneNote, PowerPoint, Word, OneDrive | ✅ | ✅ | ❌ |
| `O365HomePremRetail` | Access, Excel, OneNote, Outlook, PowerPoint, Publisher, Word, OneDrive | ✅ | ✅ | ✅ |
| `O365SmallBusPremRetail` | Access, Excel, Lync, OneNote, Outlook, PowerPoint, Publisher, Word, OneDrive | ✅ | ✅ | ❌ |
| `ProjectProRetail` | Project | ✅ | ✅ | ❌ |
| `VisioProRetail` | Visio, OneDrive | ✅ | ✅ | ❌ |

Exemple d'entrée JSON :
```json
{
  "id": "O365ProPlusRetail",
  "name": "Microsoft 365 Apps for enterprise",
  "apps": ["Access","Excel","Lync","OneNote","Outlook","PowerPoint","Publisher","Word","OneDrive"],
  "platforms": ["x64","x86"],
  "hasImage": true,
  "channels": ["Current","MonthlyEnterprise","SemiAnnual"],
  "licenseNote": "office.license.m365"
}
```
Prévoir que la liste soit facile à étendre (ajout futur de produits 2021/2024 sans toucher au code).

**Choix dans l'UI** :
- Produit (cartes avec la liste des applis incluses), architecture **x64 (recommandé) / x86**.
- Applications à exclure (cases, mode ODT) : seules les applis incluses dans le produit choisi sont proposées.
- **Langues (multi-sélection)** depuis `office-languages.json`, avec recherche, la langue de Windows présélectionnée et l'option `MatchOS` :
  `ar-sa` العربية · `bg-bg` · `cs-cz` · `da-dk` · `de-de` · `el-gr` · `en-us` · `en-gb` · `es-es` · `es-mx` · `et-ee` · `fi-fi` · `fr-fr` · `fr-ca` · `he-il` · `hi-in` · `hr-hr` · `hu-hu` · `id-id` · `it-it` · `ja-jp` · `kk-kz` · `ko-kr` · `lt-lt` · `lv-lv` · `ms-my` · `nb-no` · `nl-nl` · `pl-pl` · `pt-br` · `pt-pt` · `ro-ro` · `ru-ru` · `sk-sk` · `sl-si` · `sr-latn-rs` · `sv-se` · `th-th` · `tr-tr` · `uk-ua` · `vi-vn` · `zh-cn` · `zh-tw`
  → Langue principale = première sélectionnée ; les autres sont ajoutées comme langues supplémentaires (dans le XML ODT) ou en **Language Packs** après installation (mode rapide).
- Canal : Current / MonthlyEnterprise / SemiAnnual.
- Options : supprimer les anciennes versions (`RemoveMSI`), mises à jour automatiques on/off, raccourcis bureau, fermer les applis Office ouvertes avant l'installation.
- **Aperçu du XML** généré + bouton Exporter ; bouton **Désinstaller Office** (XML de suppression) ; barre de progression qui suit le processus `OfficeClickToRun.exe`.

**Licence** : après l'installation, afficher « Connecte-toi avec ton compte Microsoft 365 ou saisis ta clé de produit » + bouton vers la page officielle. Aucun script d'activation, aucune commande `irm` vers des activateurs tiers.

### Module 8 — Windows Update
- Profils : **Par défaut** · **Sécurité uniquement** (reporter les mises à jour de fonctionnalités de 365 jours, qualité de 4 jours) · **Mettre en pause** (avec date de fin) · **Ne pas installer les pilotes via Windows Update**.
- Bouton **réparer Windows Update** (arrêt des services, vidage SoftwareDistribution / catroot2, redémarrage des services).
- Bloquer la mise à niveau automatique vers une nouvelle version de Windows (TargetReleaseVersion).

### Module 9 — Licence (lecture seule, légal)
- Afficher : édition, type de licence, état d'activation (via `SoftwareLicensingProduct` / `slmgr /xpr`), clé OEM du BIOS si présente (partiellement masquée).
- Boutons : **Ouvrir Paramètres › Activation**, **Saisir une clé de produit** (champ → `slmgr /ipk` avec la clé de l'utilisateur), **Utiliser la clé OEM du BIOS**, **Résolution des problèmes d'activation**.
- **Interdit** : KMS non officiel, scripts MAS, HWID/Ohook, ou toute autre méthode de contournement.

### Module 10 — Fonctionnalités Windows
Cases pour activer/désactiver : **WSL 2**, Hyper-V, **Windows Sandbox**, .NET Framework 3.5, Composants hérités (DirectPlay), Client NFS, Telnet, SMB 1.0 (déconseillé, avertissement), Imprimer en PDF, IIS, Media Features. Indiquer les fonctionnalités indisponibles en édition Famille.

### Module 11 — Outils et réparation
- **Nettoyage** : fichiers temporaires, cache Windows Update, Delivery Optimization, corbeille, miniatures, journaux, `Windows.old`, nettoyage des composants DISM (`/StartComponentCleanup /ResetBase` en expert). Afficher l'**espace récupéré**.
- **Réparation** : SFC, DISM RestoreHealth, chkdsk au prochain démarrage, reconstruction du cache d'icônes, réinitialisation du Store, redémarrage de l'Explorateur.
- **Pilotes** : détection GPU (NVIDIA/AMD/Intel) avec liens vers les pilotes officiels, export des pilotes installés (sauvegarde avant réinstallation de Windows).
- **Raccourcis** vers les outils classiques : Panneau de configuration, Gestionnaire de périphériques, Services, Réseau, msconfig, Planificateur de tâches, Moniteur de ressources.
- **Rapport batterie** (portables) et **rapport système** exportable en HTML.

### Module 12 — Profils et presets
- Presets inclus : **Recommandé**, **Gamer**, **Bureau / Travail**, **Portable (batterie)**, **Minimal / Max debloat**, **PC de famille**.
- Créer son preset (apps + tweaks + DNS + plan d'alimentation), l'exporter en JSON, l'importer, le partager.
- **Mode ligne de commande / sans interface** :
  `zenith.ps1 -Config .\mon-preset.json -Run -NoUI -Reboot`
  → utile pour préparer plusieurs PC à la suite.

### Module 13 — Journal et sécurité
- Journal détaillé (horodaté) dans l'app + fichier `%LOCALAPPDATA%\Zenith\logs\`, transcription PowerShell.
- Historique des sessions avec bouton **« Annuler cette session »**.
- Liste des points de restauration + bouton pour en créer un / ouvrir la restauration système.
- Vérification de mise à jour de Zenith au lancement (comparaison avec la dernière release GitHub).

---

## 6. Idées bonus (à implémenter en Phase 6 si le temps le permet)
- **Score d'optimisation** sur 100 sur l'accueil, qui monte quand on applique les recommandations.
- **Benchmark avant/après** simple : temps de démarrage (via les logs Diagnostics-Performance), RAM utilisée au repos, nombre de processus et services.
- **Planificateur** : nettoyage automatique hebdomadaire via une tâche planifiée (optionnel, désactivable).
- **Réappliquer après une grosse mise à jour Windows** : détecte qu'un tweak a été annulé par Windows Update et propose de le remettre.
- **Mode « nouveau PC »** : assistant pas à pas (langue → apps → debloat → perf → DNS → redémarrage).
- **Vérification de santé du disque** (SMART) et alerte si SSD en fin de vie.
- **Gestionnaire de fichier hosts** avec listes de blocage pub/télémétrie (avancé, réversible).
- Version **ARM64** testée (Snapdragon X).

---

## 7. Logo et identité

- Nom officiel : **Zenith Optimization** (titre de fenêtre, README, exe : `ZenithOptimization.exe`).
- Fichiers fournis :
  - `assets/zenith-icon.svg` : l'icône seule (soleil ambre au zénith avec halo, double sommet de montagne, sur carré arrondi bleu nuit en dégradé). Sert pour la fenêtre, la barre des tâches, l'exe.
  - `assets/zenith-logo.svg` : icône + texte « ZENITH / OPTIMIZATION », pour l'écran Accueil, le README et la page d'installation.
- Générer à partir de l'icône : `logo.ico` (16, 24, 32, 48, 64, 128, 256 px) et `logo.png` 512 px. En dessous de 32 px, utiliser une variante simplifiée (soleil + un seul sommet, sans halo) pour rester lisible.
- Couleurs : bleu nuit `#0B1220` → `#1E293B`, ambre `#FBBF24` → `#F59E0B`, blanc `#F8FAFC`, gris acier `#64748B` / `#CBD5E1`.
- Afficher le logo dans la barre de titre et sur l'écran Accueil, et un petit ASCII art « ZENITH OPTIMIZATION » dans la console au lancement.

---

## 8. Phases de développement (avec critères de validation)

| Phase | Contenu | Validé quand… |
|---|---|---|
| **1. Socle** | Arborescence, `Compile.ps1`, élévation admin, détection OS, logger, backup registre, point de restauration, i18n, fenêtre WPF avec barre latérale et thème clair/sombre | `irm … \| iex` en local ouvre la fenêtre en admin, sur Win10 et Win11 |
| **2. Moteur de tweaks** | Format JSON, Invoke/Undo/Get-State, dry-run, gestion des redémarrages, modules 3 et 4 | Chaque tweak s'applique, se détecte et s'annule ; tests Pester verts |
| **3. Apps + Debloat** | Modules 1 et 2, runspaces, file d'installation | Installation de 10 apps sans geler l'UI ; debloat réversible sauf éléments marqués |
| **4. Perf + Réseau + Updates** | Modules 5, 6, 8, Wake-on-LAN avec notification BIOS | Ultimate Performance + unpark vérifiables via `powercfg` ; DNS appliqués et restaurables |
| **5. Office + Fonctionnalités + Outils + Licence** | Modules 7, 9, 10, 11 | XML ODT valide généré et installation testée en VM |
| **6. Profils, CLI, polish** | Module 12, 13, idées bonus, version exe, README avec captures | Preset exporté puis réimporté sur une autre VM donne le même résultat |

À chaque phase : lance **PSScriptAnalyzer**, les **tests Pester**, et teste dans **Windows Sandbox** ou une VM Hyper-V (Win10 22H2 + Win11 24H2). Ne passe pas à la phase suivante tant que la précédente n'est pas validée, et fais un résumé de ce qui a été fait.

---

## 9. Ce que j'attends de toi (Claude Code)
1. Lis tout ce plan, pose-moi **au maximum 5 questions** si quelque chose bloque vraiment (ex. le nom de domaine pour `irm`).
2. Propose l'architecture finale et la liste des fichiers.
3. Avance **phase par phase**, avec un commit Git clair par étape.
4. Tiens à jour `CHANGELOG.md` et un `README.md` en français (installation en une ligne, captures, FAQ, avertissements, crédits).
5. Signale-moi tout tweak que tu juges risqué ou obsolète sur les dernières builds de Windows 11 plutôt que de l'ajouter en silence.
