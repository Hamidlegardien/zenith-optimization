# Changelog

## [Non publié] — Phase 3 : applications et debloat

### Ajouté
- Module 1 — Installateur d'applications : 96 applications en 10 catégories (ID winget vérifiés), état « installé » via `winget export`, file d'installation en arrière-plan avec statut par app (en attente / en cours / terminé / erreur), mise à jour et désinstallation de la sélection, « Tout mettre à jour », export / import de la sélection en JSON.
- Chocolatey en secours, installé seulement après accord (proposé quand winget échoue ; FileZilla et RustDesk n'existent que sur Chocolatey).
- Module 2 — Debloat : 36 apps préinstallées (pubs et jeux, apps Microsoft, optionnelles avec avertissement pour Xbox), option « empêcher la réinstallation », liste protégée codée en dur (Store, Calculatrice, Photos, Bloc-notes, Terminal, Outil Capture, App Installer, frameworks).
- 12 composants Windows en tweaks réversibles : Copilot, Recall, icône Conversation, suggestions du menu Démarrer, Bing dans la recherche, pubs de l'Explorateur, astuces, « Terminer la configuration », Edge allégé, OneDrive au démarrage, désinstallation de OneDrive (refusée si les dossiers sont sauvegardés par OneDrive), suppression d'Edge (expert, risque élevé).
- Bouton Appliquer unique : réglages, suppressions et installations de toutes les pages en un seul passage ; point de restauration seulement si le système est modifié.
- Recherche globale (apps et réglages), bouton 1 clic étendu aux pubs et jeux préinstallés.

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
