# Feuille de route

## Décisions prises

- Jeu : **WoW Forever** (client 1.60.1, `## Interface: 16001`), royaume **EU PvE Normal**.
- POC à usage personnel ; publication éventuelle plus tard.
- Pas de routes mixtes, mais des routes **superposables**.
- « Meilleure route » = **max d'or par heure**, boucle **simple**, d'au moins **5-10 min** (6 min par défaut).
- Mobs ciblés : valeur d'un kill d'après la table de loot, × kills par heure.
- Distances : d'abord **à vol d'oiseau**, puis en tenant compte du terrain (étape 2).
- Règles Blizzard : affichage seulement, pas d'automatisation, pas d'aspiration de Wowhead.

## Lots

| # | Lot | État |
|---|---|---|
| 1 | Base de l'addon (toc 16001, réglages sauvegardés, `/frf`) | fait |
| 2 | Lecture de ForeverDB : farms d'une zone, points, valeurs | fait |
| 3 | Prix : TSM → Auctionator → Umbral Market → ForeverDB_Full → marchand | fait (Umbral : fichier à télécharger) |
| 4 | Moteur de route (enveloppe convexe + insertion + 2-opt + élagage, or/h, durée mini, réapparition) | fait, testé hors jeu |
| 5 | Calcul en tâche de fond (8 ms par image) | fait |
| 6 | Carte : liste « Farm », tracé des boucles, plusieurs routes en couleurs, résumé | fait, **à tester en jeu** |
| 7 | Tests hors jeu (moteur, test de fumée avec API simulée, simulateur SVG) | fait |
| 8 | Étape 2 : relief et eau | à faire |
| 9 | Minicarte (HereBeDragons-Pins), flèche vers le prochain point | à faire |
| 10 | Estimations recalées sur ton jeu (temps réel par kill/récolte, comme SkinToWin) | à faire |
| 11 | Traductions des noms (ForeverDB_Locales est déjà utilisé s'il est installé) | partiel |
| 12 | Publication (CurseForge/Wago, `.pkgmeta`, dépendance ForeverDB) | plus tard |

## Étape 2 : les zones où l'on ne peut pas marcher

ForeverDB fournit déjà ce qu'il faut, tiré des fichiers du client Forever :

- `tgrid` (base ForeverDB) : une grille de 16,7 yards par continent. `1` = pente trop raide (falaise,
  montagne), `2` = eau profonde (nage).
- `ForeverDB_Nav` (addon chargé à la demande) : un **navmesh** Recast complet du terrain, des bâtiments et des
  rampes.

Plan : remplacer la distance à vol d'oiseau entre deux points par un plus court chemin A* sur `tgrid` (pentes
interdites, eau pénalisée), calculé seulement pour les paires de points voisins de la boucle et mis en cache.
Le tracé suivra ce chemin. Le navmesh pourra venir ensuite pour plus de précision (grottes, ponts).

## Hypothèses à vérifier en jeu

- Vitesse : 7 yards/s à pied, +60 % en monture.
- 5 s par nœud récolté, 25 s par mob.
- 50 % des spawns d'herbe ou de minerai occupés.
- Réapparition des nœuds : 5 min.
- Quantité moyenne de l'objet principal par récolte : 1,5.

Tout se règle avec `/frf` (voir le README).

## Autres pistes vues pendant la recherche

- [SkinToWin](https://github.com/T-ayy-lor/SkinToWin) (MIT) : classe les zones de dépeçage par
  peaux/heure et mesure ton temps réel entre deux kills ; bonne idée pour le lot 10.
- [Umbral Market](https://umbralmarket.com/forever/developers) : API JSON gratuite des prix Forever
  (EU/US), à condition d'afficher l'attribution.
- Undermine Exchange gère Forever (`euf`), mais son API demande une clé Patreon.
