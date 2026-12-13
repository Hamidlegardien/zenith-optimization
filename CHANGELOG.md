# Changelog

## [1.4.0] — Rapidité et adresse zenith.zellijdevs.tech

### Amélioré
- Changement de page beaucoup plus rapide : Optimisations passe de 5 s à moins d'une seconde à la première ouverture, et les pages déjà vues se rouvrent presque instantanément.
- Les modules réseau de Windows sont chargés en arrière-plan à l'ouverture.
- Adresse d'installation : `irm https://zenith.zellijdevs.tech | iex`.
- Petit fondu entre les pages ; les réglages et applis cochés sont encadrés en couleur d'accent.

## [1.3.0] — Applications WinUtil et commande courte

### Ajouté
- 160 applications de WinUtil (252 au total).
- Commande d'installation courte : `irm https://zenith-optimization.vercel.app | iex`.

## [1.2.0] — Icônes et pilotes

### Ajouté
- Icônes des applications dans la page Applications (récupérées une fois depuis le site officiel de chaque appli, puis gardées en cache).
- Mise à jour des pilotes intégrée (Outils) : détection du processeur, de la carte graphique et de la carte mère, puis recherche et installation des pilotes plus récents proposés par Windows Update, avec point de restauration.

## [1.1.0] — Interface

### Ajouté
- L'icône Zenith s'affiche dans la barre des tâches (au lieu de celle de PowerShell) ; la console est masquée pendant l'utilisation.
- Contrôles aux couleurs de Zenith : cases à cocher, boutons radio, champs, liste déroulante sombre, barres de défilement fines, infobulles, survol des cartes.
- Site de présentation : https://zenith-optimization.vercel.app

## [1.0.0] — Phase 6 : profils, ligne de commande, journal, finitions

### Ajouté
- Module 12 — Profils : 6 profils intégrés (Recommandé, Gamer, Bureau, Portable, Minimal, Famille), création depuis la sélection, export / import JSON validé (seuls les identifiants connus sont gardés), chargement dans la sélection pour revue.
- Ligne de commande : `zenith.ps1 -Config <fichier|id> -Run -NoUI [-Force] [-Reboot]`, arguments transmis lors de la relance en administrateur, codes de sortie 0 / 1 / 2.
- Module 13 — Journal : journal en direct, liste des sessions avec annulation de n'importe laquelle, points de restauration (liste, création, ouverture de la restauration du système).
- Tableau de bord complet sur l'Accueil, raccourcis, page Paramètres (thème, vérification des mises à jour sur GitHub, dossier de données).
- Notification Windows à la fin d'une tâche longue quand Zenith n'est pas au premier plan.
- `logo.ico` (16 à 256 px, variante simplifiée sous 32 px) et `logo.png`, captures d'écran générées, workflow de release avec `ZenithOptimization.exe` (ps2exe) et empreintes SHA-256.

### Corrigé
- Le sélecteur Basique / Avancé suit les changements de mode faits par le code.

### Non fait (idées bonus du plan)
- Score d'optimisation, benchmark avant/après, nettoyage planifié, réapplication après une mise à jour majeure, assistant « nouveau PC », santé SMART, gestionnaire du fichier hosts, test ARM64.

## [Non publié] — Phase 5 : Office, fonctionnalités, outils, licence

### Ajouté
- Module 7 — Office officiel : 8 produits, x64 / x86, installation rapide (installateur Click-to-Run de Microsoft, langues en Language Packs) ou personnalisée (Office Deployment Tool : canal, applis exclues, plusieurs langues, MatchOS, suppression des anciennes versions, mises à jour), aperçu et export du XML, image hors ligne (vérifiée avant téléchargement), désinstallation. Chaque installateur est refusé s'il n'est pas signé par Microsoft. Aucune activation : connexion au compte ou clé de l'utilisateur.
- Module 9 — Licence Windows en lecture seule : état, canal, fin de clé, clé OEM du BIOS masquée ; Paramètres > Activation, saisie de sa propre clé (slmgr /ipk + /ato), clé du BIOS. Les clés ne sont jamais journalisées.
- Module 10 — Fonctionnalités Windows : WSL 2, Hyper-V, Windows Sandbox, .NET 3.5, DirectPlay, client NFS, Telnet, SMB 1.0 (avertissement), Imprimer en PDF, IIS, multimédia ; indisponibles grisées (édition Famille).
- Module 11 — Outils : nettoyage avec estimation et espace récupéré (temporaires, cache Windows Update, Optimisation de la distribution, corbeille, miniatures, journaux, Windows.old via le Nettoyage de disque, DISM, ResetBase en expert), réparation (SFC, DISM, chkdsk au démarrage, cache d'icônes, Store, Explorateur), liens officiels des pilotes GPU détectés, sauvegarde des pilotes, raccourcis vers les outils classiques, rapport système HTML et rapport de batterie.
- Le nettoyage ne suit jamais une jonction ou un lien symbolique.

## [Non publié] — Phase 4 : performance, réseau, Windows Update

### Ajouté
- Moteur : réglages powercfg déclaratifs (`power` dans tweaks.json), valeur d'origine mémorisée par plan pour l'annulation ; conditions matérielles `battery` et `ram32`.
- Module 5 — Performance (20 réglages) : plan Performances optimales (créé puis supprimé à l'annulation), cœurs débloqués secteur / batterie, état minimal du processeur, suspension USB, ASPM PCIe, Power Throttling, Mode Jeu, HAGS, Game DVR, optimisations plein écran, MMCSS (expert), veille prolongée, démarrage rapide, SysMain, indexation, NTFS (dernier accès, noms 8.3 en expert), compression mémoire (≥ 32 Go), services en Manuel (jamais Désactivé).
- Gestionnaire des applications au démarrage (même interrupteur que le Gestionnaire des tâches, annulable).
- Session de jeu temporaire (ferme les applis d'arrière-plan, plan le plus rapide, tout est restauré à l'arrêt).
- Module 6 — Réseau : DNS en 1 clic sur toutes les cartes actives (IPv4 + IPv6), DNS personnalisé validé, retour au DHCP, DNS over HTTPS (Windows 11), test de latence avec recommandation, vidage du cache, réinitialisation réseau (pare-feu en option), Nagle (expert), Teredo, préférence IPv4, pas de partage P2P des mises à jour.
- Wake-on-LAN : propriétés de la carte, réveil autorisé, proposition de désactiver le démarrage rapide, rappel BIOS/UEFI obligatoire avec redémarrage dans le firmware, MAC/IP copiables, envoi de paquet magique.
- Module 8 — Windows Update : pause jusqu'à une date (35 jours max), sécurité uniquement, pas de pilotes, rester sur la version actuelle, réparation (caches renommés, jamais supprimés).
- Annuler la dernière session restaure aussi DNS, réglages d'alimentation et propriétés de carte réseau.

### Corrigé
- Les scans « applications installées » et « apps préinstallées » ne gardaient qu'un seul paquet (sortie des jobs).
- Un réglage absent sur la machine (ex. ASPM) ne fait plus planter une page : il est grisé.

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
