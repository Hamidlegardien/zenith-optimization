<p align="center"><img src="assets/zenith-logo.svg" alt="Zenith Optimization" width="420"></p>

<p align="center"><b>Windows, à son meilleur niveau.</b></p>

<p align="center">
  <a href="https://github.com/Hamidlegardien/zenith-optimization/releases/latest"><img alt="Version" src="https://img.shields.io/github/v/release/Hamidlegardien/zenith-optimization?style=for-the-badge&label=Version&color=8b5cf6"></a>
  <a href="https://github.com/Hamidlegardien/zenith-optimization/releases"><img alt="Téléchargements" src="https://img.shields.io/github/downloads/Hamidlegardien/zenith-optimization/total?style=for-the-badge&logo=github&label=T%C3%A9l%C3%A9chargements&color=22d3ee"></a>
  <a href="https://github.com/Hamidlegardien/zenith-optimization/stargazers"><img alt="Étoiles" src="https://img.shields.io/github/stars/Hamidlegardien/zenith-optimization?style=for-the-badge&logo=github&label=%C3%89toiles&color=f5c518"></a>
  <a href="LICENSE"><img alt="Licence MIT" src="https://img.shields.io/badge/Licence-MIT-22c55e?style=for-the-badge"></a>
  <a href="https://github.com/Hamidlegardien/zenith-optimization/commits"><img alt="Dernier commit" src="https://img.shields.io/github/last-commit/Hamidlegardien/zenith-optimization?style=for-the-badge&label=Dernier%20commit&color=64748b"></a>
</p>

<p align="center">
  <img alt="Windows 10 / 11" src="https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4?style=for-the-badge&logo=windows&logoColor=white">
  <img alt="PowerShell" src="https://img.shields.io/badge/PowerShell-WPF-5391FE?style=for-the-badge&logo=powershell&logoColor=white">
  <img alt="FR · EN · AR" src="https://img.shields.io/badge/Langues-FR%20%C2%B7%20EN%20%C2%B7%20AR-f59e0b?style=for-the-badge">
</p>

<p align="center">
  <a href="https://github.com/Hamidlegardien/zenith-optimization/releases/latest"><b>Télécharger</b></a> ·
  <a href="CHANGELOG.md"><b>Nouveautés</b></a> ·
  <a href="https://github.com/Hamidlegardien/zenith-optimization/issues"><b>Signaler un bug</b></a>
</p>

Zenith Optimization est un utilitaire d'optimisation pour **Windows 10 22H2** et **Windows 11 23H2 / 24H2 / 25H2** : installation d'applications, debloat, confidentialité, performance, réseau, Windows Update, Office officiel, outils de réparation… avec **un vrai système d'annulation**. Interface en français, anglais et arabe (de droite à gauche).

![Accueil](docs/screenshots/home.png)

## Lancement en une ligne

Dans PowerShell :

```powershell
irm https://zenith.zellijdevs.tech | iex
```

- Zenith se relance tout seul en administrateur (fenêtre UAC).
- Rien n'est installé : l'application tourne en mémoire. Journaux, sauvegardes et préférences vont dans `%LOCALAPPDATA%\Zenith\`.
- Version `.exe` : `ZenithOptimization.exe` dans la [dernière release](https://github.com/Hamidlegardien/zenith-optimization/releases/latest), avec `SHA256SUMS.txt` pour vérifier les fichiers.

> Ce lien fonctionne dès que le dépôt est public et qu'une release (`git tag v1.0.0` puis `git push --tags`) a été publiée. Pour un domaine court, fais-le rediriger vers ce lien et mets-le dans `config/app.json`.

## Ce que fait Zenith

| Page | Contenu |
|---|---|
| **Accueil** | Tableau de bord (CPU, GPU, RAM, disques, TPM, Secure Boot, activation, plan d'alimentation, DNS, apps au démarrage, espace récupérable) et **optimisation recommandée en 1 clic** |
| **Applications** | 252 apps (winget, Chocolatey en secours avec ton accord), file d'installation sans geler l'interface, mise à jour, désinstallation, export / import de la sélection |
| **Debloat** | 36 apps préinstallées (liste protégée : Store, Calculatrice, Photos, Bloc-notes, Terminal, Outil Capture, App Installer), Copilot, Recall, Bing, pubs, OneDrive, Edge (expert) |
| **Optimisations** | 34 réglages de confidentialité et de personnalisation |
| **Performance** | Plan Performances optimales, cœurs, Mode Jeu, HAGS, services, applications au démarrage, session de jeu temporaire |
| **Réseau** | DNS en 1 clic (IPv4 + IPv6, DoH sur Windows 11, test de latence), réinitialisation, **Wake-on-LAN** avec rappel BIOS |
| **Office** | Office officiel (Click-to-Run ou Office Deployment Tool), 8 produits, 43 langues, XML exportable. Aucune activation |
| **Fonctionnalités** | WSL 2, Hyper-V, Sandbox, .NET 3.5… |
| **Mises à jour** | Pause datée, sécurité uniquement, pas de pilotes, rester sur sa version, réparation |
| **Outils** | Nettoyage, SFC / DISM / chkdsk, pilotes, rapports, **licence Windows en lecture seule** |
| **Profils** | Recommandé, Gamer, Bureau, Portable, Minimal, Famille + tes propres profils (export / import) |
| **Journal** | Journal détaillé, **annulation de n'importe quelle session**, points de restauration |

Mode **Basique** : seulement les réglages sans risque. Mode **Avancé** : tout, avec badges de risque, détails techniques et **aperçu** de ce qui va changer.

<p><img src="docs/screenshots/tweaks.png" width="49%"> <img src="docs/screenshots/apps.png" width="49%"></p>
<p><img src="docs/screenshots/network.png" width="49%"> <img src="docs/screenshots/office.png" width="49%"></p>

## Sécurité

- **Point de restauration** avant la première modification ; si la protection du système est désactivée, Zenith demande avant de continuer.
- **Chaque valeur modifiée est sauvegardée** (registre, services, tâches, DNS, alimentation, carte réseau) : « Annuler la dernière session » ou le Journal remettent les valeurs d'origine.
- Rien d'irréversible sans **confirmation explicite** ; suppressions d'apps et d'Edge signalées en rouge.
- Les installateurs Office sont refusés s'ils ne sont pas **signés par Microsoft**.
- Le nettoyage ne suit jamais une jonction ou un lien symbolique.
- **Aucun contournement de licence** (ni KMS, ni MAS, ni HWID) : Zenith affiche l'état d'activation et utilise ta propre clé avec les outils officiels.

## Préparer plusieurs PC (ligne de commande)

```powershell
.\zenith.ps1 -Config .\mon-profil.json -Run -NoUI -Reboot
```

- `-Config` : un fichier de profil exporté depuis la page Profils, ou le nom d'un profil intégré (`recommended`, `gamer`, `office`, `laptop`, `minimal`, `family`).
- `-Run` applique sans fenêtre ; sans `-Run`, la fenêtre s'ouvre avec le profil sélectionné.
- Sans point de restauration possible, rien n'est fait (code 2) sauf avec `-Force`.
- Codes de sortie : `0` tout appliqué, `1` certains éléments ont échoué, `2` arrêté.

## FAQ

**Est-ce que je peux tout annuler ?** Oui pour les réglages : Journal › Annuler cette session. Les apps préinstallées supprimées se réinstallent depuis le Microsoft Store.

**Pourquoi un réglage est grisé ?** Il ne s'applique pas à ta version de Windows ou à ton matériel (ex. barre des tâches à gauche sur Windows 10).

**Mon antivirus bloque le script ?** Les scripts lancés par `irm | iex` et les .exe générés par ps2exe sont parfois signalés. Tout le code est dans ce dépôt ; compare les empreintes avec `SHA256SUMS.txt`.

**Les réglages « expert » ?** Leur effet est incertain sur les builds récentes : essaie-les un par un et annule s'ils n'apportent rien.

**Ça marche sur Windows 11 ?** Oui, mais testé surtout sur Windows 10 22H2 : vérifie dans une VM Windows 11 24H2 avant un usage en masse.

## Avertissements

- Utilise Zenith sur un PC que tu administres. En entreprise, les stratégies de groupe peuvent annuler certains réglages.
- Les réglages s'appliquent au compte qui lance Zenith : si l'UAC est validé avec un autre compte administrateur, les réglages utilisateur vont à ce compte-là.
- Les traductions arabes doivent encore être relues par un arabophone.

## Développement

Prérequis : Windows PowerShell 5.1, Pester 5+ et PSScriptAnalyzer (`Install-Module Pester, PSScriptAnalyzer -Scope CurrentUser`).

| Commande | Rôle |
|---|---|
| `.\scripts\start.ps1` | Lance Zenith depuis les sources (mêmes paramètres que `zenith.ps1`) |
| `.\Compile.ps1` | Génère `zenith.ps1` (un seul fichier ASCII) |
| `Invoke-Pester tests` | Tests |
| `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1` | Lint |
| `.\tools\Check-Translations.ps1` | Clés de traduction manquantes |
| `.\tools\Build-Assets.ps1` | `logo.png` et `logo.ico` |
| `.\tools\Capture-Screenshots.ps1` | Captures de `docs/screenshots` |
| `.\tools\Serve.ps1` | Sert `zenith.ps1` en local pour tester `irm \| iex` |

Une release = un tag `v*` : la CI vérifie tout, compile `zenith.ps1`, construit `ZenithOptimization.exe` (ps2exe) et publie les deux.

### Ajouter un réglage, une app, un profil

Tout se passe dans `config/*.json`, sans toucher au code : `tweaks.json` (registre avec `value` / `originalValue`, services, tâches, réglages `power`, scripts avec `detect`), `applications.json`, `appx.json`, `presets/*.json`. Ajoute les textes dans `config/lang/*.json` : les tests vérifient le format et les traductions.

### Arborescence

```
functions/core        Journal, sauvegarde, registre, point de restauration, OS, élévation, i18n, jobs
functions/tweaks      Moteur de réglages (état, appliquer, annuler, aperçu)
functions/apps        winget, Chocolatey, file d'installation
functions/debloat     Apps préinstallées, OneDrive, Edge
functions/performance Alimentation, démarrage, session de jeu
functions/network     DNS, DoH, réseau, Wake-on-LAN
functions/updates     Windows Update
functions/office      Office officiel
functions/features    Fonctionnalités Windows
functions/tools       Nettoyage, réparation, pilotes, rapports, licence
functions/profiles    Profils et ligne de commande
functions/ui          Fenêtre WPF et pages
xaml/                 Fenêtre, thèmes, pages
config/               Données JSON et traductions
```

## Crédits

Voir [CREDITS.md](CREDITS.md). Licence : [MIT](LICENSE).

---

<div align="center">

<sub>⭐ Si le projet te plaît, laisse une étoile sur GitHub !</sub>

<sub>Développé par <a href="https://github.com/Hamidlegardien">Hamid</a></sub>

</div>
