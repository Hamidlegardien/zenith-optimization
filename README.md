# Zenith Optimization

> Windows, à son meilleur niveau.

Utilitaire d'optimisation pour **Windows 10 22H2** et **Windows 11 23H2 / 24H2 / 25H2** : installation d'applications, debloat, confidentialité, performance, réseau, Office officiel… avec un vrai système d'annulation.

> ⚠️ **Projet en cours — Phase 1 (socle).** La fenêtre s'ouvre mais **aucune modification du système n'est encore disponible.**

## Lancement en une ligne

Dans PowerShell :

```powershell
irm https://zenith.example.invalid | iex
```

*(Domaine provisoire : l'adresse définitive sera publiée à la première version.)*

Zenith se relance tout seul en administrateur. Rien n'est installé : l'application tourne en mémoire, ses journaux, sauvegardes et préférences vont dans `%LOCALAPPDATA%\Zenith\`.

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
functions/core   Logger, Backup, RestorePoint, OSDetect, Elevation, I18n, Settings, Resources
functions/ui     Fenêtre WPF, navigation, pages
xaml/            MainWindow, thèmes clair/sombre, pages
config/lang      Traductions (fr, en, ar)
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
