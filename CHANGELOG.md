# Changelog

## [Non publié] — Phase 1 : socle

### Ajouté
- Arborescence du projet, `Compile.ps1` qui produit un `zenith.ps1` unique (ASCII, ressources en base64).
- Lancement `irm | iex` avec relance automatique en administrateur (et en STA pour WPF).
- Détection de l'OS (Windows 10 / 11 par numéro de build, édition, architecture).
- Journal horodaté + transcription dans `%LOCALAPPDATA%\Zenith\logs\`.
- Sauvegarde / restauration des valeurs de registre par session (`backup\<session>.json`).
- Création de point de restauration (compatible PowerShell 7).
- Préférences (`settings.json`), traductions fr / en / ar avec repli anglais, RTL pour l'arabe.
- Fenêtre WPF : barre latérale, barre du haut, barre d'actions, thème clair / sombre qui suit Windows, page Accueil.
- Tests Pester, PSScriptAnalyzer, vérification des traductions, CI GitHub Actions.
