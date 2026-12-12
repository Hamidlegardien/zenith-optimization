# Zenith Optimization

> Windows, à son meilleur niveau.

Utilitaire d'optimisation pour **Windows 10 22H2** et **Windows 11 23H2 / 24H2 / 25H2** : installation d'applications, debloat, confidentialité, performance, réseau, Office officiel… avec un vrai système d'annulation.

> ⚠️ **Projet en cours — Phase 5.** Tous les modules sont disponibles. Restent pour la Phase 6 : profils et presets, mode ligne de commande, page Journal, tableau de bord complet, version .exe.

## Lancement en une ligne

Dans PowerShell :

```powershell
irm https://zenith.example.invalid | iex
```

*(Domaine provisoire : l'adresse définitive sera publiée à la première version.)*

Zenith se relance tout seul en administrateur. Rien n'est installé : l'application tourne en mémoire, ses journaux, sauvegardes et préférences vont dans `%LOCALAPPDATA%\Zenith\`.

## Ajouter un réglage

Tout se passe dans `config/tweaks.json`, sans toucher au code : clés de registre (`value` + `originalValue`, ou `"<RemoveEntry>"` si la valeur n'existe pas par défaut), services, tâches planifiées, versions de Windows (`os`, `minBuild`), niveau (`basic` / `advanced` / `expert`) et risque. Ajoute le titre et la description dans `config/lang/*.json` : les tests vérifient le format et les traductions.

> Les réglages s'appliquent au compte qui lance Zenith. Si l'élévation se fait avec un **autre** compte administrateur, les réglages « utilisateur » (HKCU) s'appliquent à ce compte-là.

## Sécurité

- Point de restauration automatique avant la première modification.
- Sauvegarde de chaque valeur de registre touchée, restaurable à tout moment.
- Aucune action irréversible sans confirmation explicite.
- **Aucun contournement de licence** : Zenith affiche seulement l'état d'activation et ouvre les paramètres officiels.

## Développement

Prérequis : Windows PowerShell 5.1, [Pester](https://pester.dev) 5+ et PSScriptAnalyzer :

```powershell
Install-Module Pester, PSScriptAnalyzer -Scope CurrentUser
```

| Commande | Rôle |
|---|---|
| `.\scripts\start.ps1` | Lance Zenith directement depuis les sources |
| `.\Compile.ps1` | Génère `zenith.ps1` (un seul fichier, ASCII) |
| `Invoke-Pester tests` | Tests |
| `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1` | Lint |
| `.\tools\Check-Translations.ps1` | Clés de traduction manquantes |

### Tester `irm | iex` en local

```powershell
.\Compile.ps1
Start-Process powershell '-NoExit -File tools\Serve.ps1'
$env:ZENITH_URL = 'http://localhost:8080/zenith.ps1'; irm $env:ZENITH_URL | iex
```

### Tester sous Windows 11

Windows Sandbox reprend la version de l'hôte : pour Windows 11, utilise une VM Hyper-V Windows 11 24H2. Copie `zenith.ps1` dans la VM, puis lance `powershell -ExecutionPolicy Bypass -File .\zenith.ps1`.

### Arborescence

```
functions/core   Logger, Backup, Registry, RestorePoint, OSDetect, Elevation, I18n, Settings, Resources, Job (runspace)
functions/tweaks Moteur de tweaks (état, appliquer, annuler, aperçu)
functions/apps   winget, Chocolatey (secours), file d'installation
functions/debloat Apps préinstallées (liste protégée), OneDrive, Edge
functions/performance Plans et réglages powercfg, démarrage, session de jeu
functions/network DNS, DoH, latence, reset, Wake-on-LAN
functions/updates Pause, réparation, version cible de Windows Update
functions/office Office officiel (Click-to-Run, ODT), téléchargements signés
functions/features Fonctionnalités Windows facultatives
functions/tools  Nettoyage, réparation, pilotes, rapports, licence (lecture seule)
functions/ui     Fenêtre WPF, navigation, pages, dialogues
xaml/            MainWindow, thèmes clair/sombre, pages, dialogues
config/          tweaks.json, applications.json, appx.json, dns.json, office.json, office-languages.json, features.json, lang/
tools/           Check-Translations, Serve
tests/           Tests Pester
```

Règles de code : fichiers `.ps1` en **ASCII uniquement** (tout texte visible passe par `config/lang/*.json`), fonctions préfixées `Z`.

## Langues

Français, English, العربية (RTL). D'autres langues arriveront, marquées « bêta » tant qu'elles ne sont pas relues.

## FAQ

**Pourquoi PowerShell ?** Présent sur tous les Windows, sans rien à installer.

**Mon antivirus bloque le script ?** Les scripts lancés en `irm | iex` sont parfois signalés. Le code source complet est dans ce dépôt.

## Crédits

Voir [CREDITS.md](CREDITS.md). Licence : [MIT](LICENSE).
