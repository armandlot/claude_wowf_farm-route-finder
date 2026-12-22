# Feuille de route — Nae's Farm Finder (anciennement Farm Route Finder)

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
| 3 | Prix : TSM → Forever Profiteer → Auctionator → ForeverDB_Full → marchand | fait (source Umbral Market retirée avant la diffusion publique) |
| 4 | Moteur de route (enveloppe convexe + insertion + 2-opt + élagage, or/h, durée mini, réapparition) | fait, testé hors jeu |
| 5 | Calcul en tâche de fond (8 ms par image) | fait |
| 6 | Carte : liste « Farm », tracé des boucles, plusieurs routes en couleurs, résumé | fait, **à tester en jeu** |
| 7 | Tests hors jeu (moteur, test de fumée avec API simulée, simulateur SVG) | fait |
| 8 | Info-bulles des points et interface en 7 langues | fait |
| 9 | Choix de la zone dans la liste, meilleures zones du moment (top 3 par métier et mobs ciblés) | fait |
| 10 | Intégration Auctionator (recalcul après un scan) et date des prix dans les info-bulles | fait |
| 11 | Releases GitHub automatiques (workflow `release.yml`) | fait |
| 12 | Filtre « pour moi » : métiers, compétence et niveau du personnage | fait (v0.6.0) |
| 13 | Sessions de farm et historique (or/h réel, à l'époque et aux prix actuels, classement de tes farms) | fait (v0.7.0) |
| 14 | Boucle de ta zone sur la minicarte (zoom, rotation, minicarte carrée) | fait (v0.8.0) |
| 15 | Forever Profiteer comme source de prix (mis à jour toutes les heures) | fait (v0.9.0) |
| 16 | Page de réglages (Options > AddOns) et bouton sur la minicarte | fait (v0.10.0) |

**Rien n'a encore été testé dans le vrai jeu** : tout est vérifié hors jeu, avec une API WoW simulée et les
vraies données ForeverDB. La recette en jeu est l'idée n°1 du backlog.

## Versions publiées

| Version | Contenu |
|---|---|
| v0.2.0 | Routes sur la carte, liste par région, compatibilité OpenMap |
| v0.4.1 | Info-bulles, 7 langues, choix de la zone, meilleures zones du moment (métiers et mobs ciblés) |
| v0.5.0 | Intégration Auctionator, date des prix dans les info-bulles |
| v0.8.0 | Filtre « pour moi », sessions de farm et historique, minicarte |
| v0.9.0 | Forever Profiteer comme source de prix |
| v0.10.0 | Page de réglages (Options > AddOns) et bouton sur la minicarte |
| v0.10.1 | Correctif : plus d'erreur Lua en donjon (valeurs secrètes du jeu ignorées) |
| v0.10.2 | Date des prix Forever Profiteer lue dans ses données, commande `/frf fpinfo` |
| v0.11.0 | Nouveau nom « Nae's Farm Finder » (fichiers `naefarmfinder`), licence MIT, source Umbral Market retirée, README en anglais |
| v0.11.1 | Minicarte : cercles creux à la place des points pleins (les nœuds restent visibles) |
| v0.11.2 | Sessions : un passage bref dans la zone voisine ne coupe plus la session, raison de fin affichée |
| v0.12.0 | Freezes corrigés (calculs découpés, classement relancé seulement si un farm devient accessible, minicarte redessinée si on bouge), `/frf perf` |

La suite (étape 2, minicarte, temps réels, publication...) est dans **`BACKLOG.md`**.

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
- Lotus noir : un seul à la fois par zone, réapparition 45 min.
- Taille de la minicarte selon le zoom : valeurs du jeu d'origine (466 yards de diamètre au zoom 0 dehors).
- Sorts de récolte reconnus par leurs identifiants du jeu d'origine (rangs 1 à 4) pour les sessions de farm.
- API non vérifiées sur leur code source : rappel `RegisterForDBUpdate` d'Auctionator, fonctions internes
  de Forever Profiteer (`Prices.Sell`, `Analyzer.SaleAt`, messages `PRICES_UPDATED`).

Tout se règle avec `/frf` (voir le README).

## Autres pistes vues pendant la recherche

- [SkinToWin](https://github.com/T-ayy-lor/SkinToWin) (MIT) : classe les zones de dépeçage par
  peaux/heure et mesure ton temps réel entre deux kills ; idée n°3 du backlog.
- [Forever Profiteer](https://github.com/glides/forever-profiteer-releases) (All Rights Reserved) : prix
  horaires de tous les hôtels des ventes Forever via son appli ; utilisé comme source de prix, lu en jeu.
- [Umbral Market](https://umbralmarket.com/forever/developers) : API JSON gratuite des prix Forever
  (EU/US), à condition d'afficher l'attribution.
- Undermine Exchange gère Forever (`euf`), mais son API demande une clé Patreon.
