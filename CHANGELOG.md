# Changelog

## [Non publié] — Phase 2 : moteur de tweaks

### Ajouté
- Moteur de tweaks déclaratif (`config/tweaks.json`) : détection d'état (appliqué / non appliqué / partiel), application, annulation vers les valeurs Windows par défaut, aperçu (dry-run).
- Sauvegarde étendue aux services et tâches planifiées ; « Annuler la dernière session » restaure les valeurs d'origine réelles.
- Point de restauration avant la première modification (avec choix de continuer si la protection du système est désactivée).
- Actions longues dans un runspace séparé : l'interface ne gèle plus, la progression s'affiche dans la barre du bas.
- Redémarrages regroupés en fin d'action (Explorateur ou PC, toujours sur confirmation).
- Module 3 — Confidentialité : 14 réglages (télémétrie, tâches de télémétrie, historique d'activité, ID publicitaire, saisie, reconnaissance vocale, Office, PowerShell 7, NVIDIA si GPU détecté…).
- Module 4 — Personnalisation : 20 réglages (mode sombre, barre des tâches, menu clic droit complet, Explorateur, souris, Verr. Num…).
- Page Optimisations : cartes avec état, mode Basique (sans risque uniquement) / Avancé (badges de risque, détails techniques, aperçu), recherche.
- Bouton « Optimiser en 1 clic » sur l'Accueil (réglages marqués recommandés).

### Écarté volontairement
- Wi-Fi Sense : supprimé de Windows depuis la version 1803.
- Caméra et micro : non inclus dans le blocage des accès apps (casserait Teams, Discord, etc.).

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
