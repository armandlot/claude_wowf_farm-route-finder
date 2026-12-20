# Backlog — idées d'amélioration

Priorité : **P1** = à faire bientôt, **P2** = utile, **P3** = plus tard. Taille : S (quelques heures),
M (une journée), L (plusieurs jours). Les lots déjà faits sont dans `ROADMAP.md`.

## Vérifier et fiabiliser

| # | Idée | Prio | Taille |
|---|---|---|---|
| 1 | **Recette en jeu** : liste Farm et choix de zone, tracés, info-bulles, OpenMap, filtre « pour moi » (métiers lus), sessions (récolte, kill, dépeçage détectés), minicarte (échelle et rotation), rappel Auctionator après un scan, prix Forever Profiteer (`/frf detail` doit montrer `fp`) | P1 | M |
| 2 | **Test de fumée dans la CI** : récupérer forever-db dans le workflow pour lancer `smoke_ingame.lua` à chaque Release (aujourd'hui 6 suites de tests tournent, mais pas celui qui charge l'addon entier avec les vraies données) | P1 | S |
| 3 | **Mesurer tes vrais temps** (récolte, kill + dépeçage, vitesse) à partir des événements du jeu, et proposer de recaler les réglages, comme SkinToWin (lecture seule, aucune automatisation) | P2 | M |
| 4 | Compléter les **nœuds rares** (un seul présent à la fois, réapparition longue) au-delà du Lotus noir, d'après ce qu'on observe en jeu | P2 | S |

## Classement des meilleures zones

| # | Idée | Prio | Taille |
|---|---|---|---|
| 5 | ~~**Filtre « pour moi »**~~ : fait en v0.6.0 (métiers, compétence, niveau) | — | — |
| 5b | ~~**Sessions de farm et historique**~~ : fait en v0.7.0 (or/h réel, à l'époque et aux prix actuels, classement de tes farms) | — | — |
| 5c | Utiliser tes sessions pour **corriger les estimations** (vrais temps par nœud/kill, vrai butin) dans le calcul des routes | P2 | M |
| 6 | **Garder le classement d'une session à l'autre** (SavedVariables), recalculé seulement si les prix ou les réglages ont changé : plus d'attente de 20 s à chaque connexion | P2 | S |
| 7 | Option pour inclure les **élites** dans le top des mobs ciblés (en groupe), avec un temps par kill à part | P3 | S |
| 8 | **Liquidité** : pénaliser les objets qui se vendent peu (quantités vues à l'hôtel des ventes) | P3 | M |

## Carte et interface

| # | Idée | Prio | Taille |
|---|---|---|---|
| 9 | **Sens de la boucle** (petites flèches) et **point de départ** le plus proche de toi | P3 | S |
| 10 | ~~**Minicarte**~~ : boucle, arrêts et spawns sur la minicarte, fait en v0.8.0 | — | — |
| 10b | Flèche vers le **prochain arrêt** de la boucle (sur la minicarte ou à l'écran) | P3 | S |
| 11 | ~~**Panneau de réglages**~~ dans les options du jeu, avec un bouton sur la minicarte : fait en v0.10.0 | — | — |
| 12 | Envoyer la boucle vers **TomTom** (points de passage), pour qui utilise cet addon | P3 | S |
| 13 | Couleur des arrêts selon ce qu'ils rapportent | P3 | S |

## Distances réalistes (étape 2)

| # | Idée | Prio | Taille |
|---|---|---|---|
| 14 | **Relief et eau** : plus court chemin A* sur la grille `tgrid` de ForeverDB (falaises interdites, eau pénalisée), tracé qui suit ce chemin | P2 | L |
| 15 | **Navmesh** `ForeverDB_Nav` pour les grottes, ponts et bâtiments | P3 | L |
| 16 | Grottes et mines sur plusieurs niveaux (sous-cartes) | P3 | M |

## Prix

| # | Idée | Prio | Taille |
|---|---|---|---|
| 16b | ~~**Forever Profiteer**~~ comme source de prix (mis à jour toutes les heures par son appli) : fait en v0.9.0 | — | — |
| 17 | **Script planifié sur ton PC** (PowerShell + tâche planifiée Windows) qui met à jour les prix Umbral dans le dossier AddOns — moins utile avec l'appli Forever Profiteer | P3 | S |
| 18 | Workflow GitHub quotidien qui rafraîchit les prix Umbral et publie une Release (utile surtout pour une diffusion publique) | P3 | S |
| 19b | Date des prix Forever Profiteer : lire celle de ses données (aujourd'hui, heure du dernier message reçu) | P3 | S |
| 19 | Afficher la **source du prix** de chaque objet dans l'info-bulle d'un point (TSM, Auctionator, Umbral...) | P3 | S |

## Publication (plus tard)

| # | Idée | Prio | Taille |
|---|---|---|---|
| 20 | CurseForge / Wago : `.pkgmeta`, dépendance ForeverDB, captures d'écran, licence (ForeverDB est lu en jeu, rien n'est copié ; attribution Umbral) | P3 | M |
