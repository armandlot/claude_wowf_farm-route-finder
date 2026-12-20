# Farm Route Finder (POC) — WoW Forever

Addon pour **World of Warcraft: Forever** (Interface 16001). Sur la carte d'une zone, une liste déroulante
**« Farm »** propose tous les farms possibles de la zone :

- **Herboristerie**
- **Minage**
- **Dépeçage**
- **Mobs ciblés** (or ramassé + butin, à partir des tables de loot)

Coche un farm : l'addon trace **la boucle qui rapporte le plus d'or par heure**, d'une durée d'au moins
6 minutes (réglable), pour ne pas dépasser ~10 changements de couche (layer) par heure. Tu peux cocher
plusieurs farms : les routes se **superposent**, chacune dans sa couleur, avec leurs estimations sous la liste.

En résumé, l'addon propose aussi :

- le **choix de la zone** dans la liste (ta zone actuelle par défaut) ;
- les **meilleures zones du moment** : top 3 par métier et pour les mobs ciblés, limité par défaut à ce que
  ton personnage peut faire (filtre **« pour moi »** : métiers, compétence, niveau) ;
- la boucle de ta zone sur la **minicarte** ;
- les **sessions de farm** : ton or/h réel, mesuré pendant que tu farmes, avec un **historique** qui compare
  l'or/h de l'époque et l'or/h aux prix actuels ;
- des prix lus en jeu dans **TSM**, **Forever Profiteer** (mis à jour toutes les heures) ou **Auctionator**,
  avec la date des prix dans les info-bulles.

**Survole un point** de la carte pour voir ce qu'il faut trouver à cet endroit : l'herbe, le filon ou le mob
(avec son niveau), le numéro de l'arrêt dans la boucle, le gain attendu et le butin possible avec ses
chances et ses prix.

**Langues :** l'interface suit la langue du client. Elle est traduite en anglais, français, allemand,
espagnol, italien, portugais (Brésil) et russe ; les autres langues s'affichent en anglais. Les noms des
herbes, minerais et mobs viennent de ForeverDB_Locales, livré avec ForeverDB. Les noms des objets et des
zones viennent du jeu.

## Installation

1. Installe **ForeverDB** (CurseForge, projet `forever-db`). C'est la base de données qui fournit les
   points de récolte, les spawns, le dépeçage et les tables de loot de WoW Forever. L'addon la charge
   seulement à l'ouverture de la liste (elle pèse ~60 Mo en mémoire).
2. Copie le dossier `FarmRouteFinder/` dans le dossier `Interface/AddOns` de ton client WoW Forever.
3. Optionnel, pour les prix : **TradeSkillMaster** (avec l'appli TSM), **Forever Profiteer** (avec son
   appli de bureau pour des prix EU rafraîchis toutes les heures) et/ou **Auctionator**. Sans eux, l'addon
   utilise les prix de secours d'Umbral Market livrés dans le zip, puis les prix marchands.
4. Optionnel : **OpenMap** (carte du monde assemblée), voir plus bas.

## Utilisation avec OpenMap

L'addon fonctionne aussi avec [OpenMap](https://www.curseforge.com/wow/addons/openmap), la carte assemblée
de WoW Forever :

- Les routes sont tracées sur la carte assemblée, celles des régions voisines aussi quand elles sont dans
  la vue.
- La liste **Farm** et le résumé concernent la région **au centre de la vue**.
- Le menu d'OpenMap contient un interrupteur **Routes de farm** (section *Farm Route Finder*), qu'on peut
  épingler sur la barre de boutons d'OpenMap. Clic gauche : afficher / masquer les routes. Clic droit :
  ouvrir la liste des farms de la région.
- En combat, OpenMap affiche sa propre vue par-dessus la carte de Blizzard : les routes y sont masquées
  jusqu'à la fin du combat.

## Utilisation

Ouvre la carte, puis clique sur **Farm : <zone>** en haut à droite, choisis une catégorie et coche un ou
plusieurs farms. Les spawns connus apparaissent en petits points pâles, la boucle en trait plein.

- **Zone** : la liste porte sur la zone affichée sur la carte, ou sur ta zone actuelle si la carte montre un
  continent. Le sous-menu **Zone** permet d'en choisir une autre (ta zone actuelle en premier, puis par
  continent) : la carte s'y déplace. Naviguer dans la carte change aussi la zone de la liste.
- **Minicarte** (activée par défaut) : les routes cochées pour la zone où tu te trouves s'affichent aussi
  sur la minicarte, autour de toi : la boucle en trait plein, ses arrêts, et les spawns connus en pâle. Le
  tracé suit le zoom (dehors et dedans), la minicarte qui tourne et les minicartes carrées, et s'arrête au
  bord. Se désactive dans la liste (« Afficher sur la minicarte ») ou avec `/frf minicarte`.
- **Réglages** : *Options du jeu > AddOns > Farm Route Finder*, le bouton de l'addon sur le bord de la
  minicarte (clic gauche), l'entrée « Réglages » de la liste **Farm** ou `/frf options`. On y trouve
  l'affichage (routes, minicarte, bouton, filtre « pour moi », dépeçage), la source des prix et la source
  TSM, et les curseurs du calcul (monture, durée de boucle, temps par nœud et par mob, spawns occupés,
  objets par récolte, détour), plus un bouton « Réglages par défaut ». Chaque changement recalcule les
  routes et le classement.
- **Bouton de la minicarte** : clic gauche, réglages ; clic droit, historique des sessions ; se déplace en
  le glissant le long du bord. Se masque dans les réglages ou avec `/frf bouton`.
- **Pour moi** (activé par défaut) : l'addon lit le niveau de ton personnage et ses métiers de récolte
  (herboristerie, minage, dépeçage, avec leur rang). Le classement ne garde que ce que tu peux faire :
  nœuds à ta portée (compétence requise ; à défaut, niveau de la zone), peaux de mobs que tu sais dépecer,
  mobs au plus 2 niveaux au-dessus de toi. Dans la liste d'une zone, ce qui n'est pas à ta portée reste
  visible, grisé, avec ce qui manque en rouge. Se désactive dans la liste (« Seulement ce que je peux
  farmer ») ou avec `/frf filtre`. Le classement est refait quand tu montes de niveau ou de compétence.
- **Meilleures zones du moment** : survole le bouton **Farm** pour voir le top 3 des zones par métier
  (herboristerie, minage, dépeçage) et pour les mobs ciblés (hors élites), en or par heure. Le sous-menu **Meilleures zones** contient la même
  liste : un clic ouvre la zone et trace la route. Le classement est calculé en tâche de fond (une vingtaine
  de secondes la première fois), puis refait toutes les 30 minutes ou quand tu changes un réglage.

Les commandes s'écrivent en français ou en anglais, quelle que soit la langue du client.

| Commande | En anglais | Effet |
|---|---|---|
| `/frf` | | aide et réglages actuels |
| `/frf monture 60` | `mount` | bonus de vitesse de la monture en % (0 = à pied, 60, 100) |
| `/frf boucle 6` | `loop` | durée minimale d'une boucle, en minutes |
| `/frf prix auto` | `price` | source des prix : `auto`, `tsm`, `fp`, `auctionator`, `umbral`, `fdb`, `vendor` |
| `/frf tsm DBMarket` | | source de prix TSM (toute chaîne de prix TSM valide) |
| `/frf recolte 5` / `/frf combat 25` | `gather` / `kill` | secondes passées par nœud / par mob |
| `/frf occupation 0.5` | `occupancy` | part des points de spawn d'herbe/minerai occupés à un instant donné |
| `/frf depecage on` | `skin` | ajoute la valeur du dépeçage au farm de mobs |
| `/frf filtre` | `filter` | filtre « pour moi » : active / désactive (`on`, `off`) |
| `/frf minicarte` | `minimap` | affiche / masque la boucle de ta zone sur la minicarte |
| `/frf historique` | `history` | fenêtre de l'historique des sessions de farm |
| `/frf options` | `reglages` | page de réglages |
| `/frf bouton` | `button` | affiche / masque le bouton de la minicarte |
| `/frf detail` | | détail des gains (objets, chances, prix et leur source) des routes affichées |
| `/frf fpinfo` | | dates trouvées dans les données de Forever Profiteer (diagnostic de la date des prix) |
| `/frf afficher` | `show` | affiche / masque les routes |
| `/frf effacer` | `clear` | enlève les routes de la carte affichée |

## D'où viennent les données

| Besoin | Source | Comment |
|---|---|---|
| Points de récolte, spawns des mobs, dépeçage, or par mob, tables de loot, temps de réapparition, contours des zones | [ForeverDB](https://github.com/foreverfraddons/forever-db) (GPL-3.0) : données du client Forever, QuestieDB (Forever), VMaNGOS/cMaNGOS et relevés de joueurs sur Forever | lue **en jeu**, rien n'est copié dans cet addon |
| Prix HV | TSM (`TSM_API`), puis [Forever Profiteer](https://github.com/glides/forever-profiteer-releases), puis Auctionator (`Auctionator.API.v1`) | lus **en jeu** ; rien n'est copié (Forever Profiteer est « All Rights Reserved ») |
| Prix de secours | [Umbral Market](https://umbralmarket.com/forever) (EU, royaumes PvE) | fichier `Prices_Umbral.lua` rempli par `tools/fetch_umbral_prices.sh` ; « Data by Umbral Market » est affiché comme l'exigent leurs conditions |
| Prix de secours n°2 | relevés HV de ForeverDB_Full | seulement si ForeverDB_Full est déjà chargé |
| Plancher | prix de vente au marchand | API du jeu, sinon ForeverDB |

Le prix retenu est `max(prix HV − 5 % de commission, prix marchand)`.

### Prix à jour toutes les heures avec Forever Profiteer

Avec l'addon **Forever Profiteer** et son application de bureau (Windows) lancée, les prix de ton hôtel des
ventes EU sont rafraîchis toutes les heures ; ils arrivent en jeu à la connexion ou au `/reload`. Farm Route
Finder les lit en jeu (source `fp`, juste après TSM en mode `auto`) et recalcule routes et classement quand
Forever Profiteer annonce de nouveaux prix ou la fin d'un scan.

Forever Profiteer n'a pas d'API publique documentée : l'addon utilise les mêmes fonctions que d'autres
addons (`ForeverProfiteer.Prices.Sell`, sinon `Analyzer.SaleAt`), chaque appel est protégé, et si elles
changent, la source suivante (Auctionator, Umbral...) prend le relais.

### Mettre les prix à jour avec Auctionator

Avec [Auctionator](https://www.curseforge.com/wow/addons/auctionator) installé, fais un scan à l'hôtel des
ventes (scan complet, ou simples recherches). Dès que sa base de prix change, l'addon note l'heure, efface
ses prix en cache et recalcule les routes affichées et le classement des meilleures zones (quelques
secondes après la fin du scan). Rien à recharger.

Les info-bulles (bouton **Farm** et points de la carte) indiquent la **date des prix** :
- Auctionator : heure du dernier scan vu par l'addon (avant le premier, l'âge des prix d'Auctionator) ;
- Umbral Market : date du relevé contenu dans `Prices_Umbral.lua`.

## Règles de Blizzard

L'addon respecte les règles des addons : il ne fait **qu'afficher** des informations. Il n'automatise aucune
action (déplacement, ciblage, récolte), ne contacte pas internet (c'est impossible en jeu), n'est pas payant
et son code n'est pas obscurci. Les données externes viennent de bases ouvertes. Wowhead n'est pas aspiré :
leurs conditions l'interdisent.

## Sessions de farm et historique

L'addon mesure ce que tu gagnes vraiment, à partir des événements du jeu (lecture seule) :

- **Début** : au premier butin de farm dans une zone : une récolte (herbe, minerai : reconnue par le sort
  de récolte lancé), un dépeçage, ou le butin d'un mob tué. Les coffres et autres objets ne comptent pas.
- **Fin** : quand tu changes de zone, ou après 15 min sans butin. L'heure de fin est celle du **dernier
  butin** (le trajet vers une autre zone ne compte pas). Un `/reload` ou une reconnexion dans la même zone
  ne coupe pas la session.
- **Gardée** seulement avec au moins 5 min (du premier au dernier butin) et 5 butins.
- **Contenu** : objets reçus (messages « Vous recevez le butin », dans la langue du client) avec leur prix
  au moment du farm, et l'or ramassé.

La fenêtre **Historique** (liste **Farm** > « Historique des sessions », ou `/frf historique`) a deux onglets :

- **Sessions** : date, zone, activité (type et cible principale), durée, **or/h à l'époque**, **or/h
  actuel** (le même butin aux prix d'aujourd'hui) et l'écart. Clic sur un en-tête pour trier, clic droit
  sur une session pour la supprimer.
- **Classement** : tes farms (même zone, même activité, même cible) avec le nombre de sessions, le temps
  total, la meilleure session et la moyenne aux prix actuels.

## Comment la boucle est choisie

1. Chaque spawn vaut sa **valeur attendue**. Pour la récolte : chance × quantité × prix de chaque objet du
   nœud, × part des spawns occupés. Pour un mob : or moyen + Σ chance de drop × prix (+ dépeçage si activé).
2. Les spawns à moins de 30 yards sont fusionnés.
3. Autour des coins les plus riches, on essaie des groupes de points de taille croissante. Chaque tournée
   est construite par enveloppe convexe et insertion la moins chère, puis le 2-opt retire les croisements :
   la boucle est donc simple.
4. On retire les points dont le détour coûte plus qu'il ne rapporte, tant que la boucle dure au moins la
   durée minimale.
5. Calcul : `durée = distance × 1,25 / vitesse + temps par point`. Un point ne rapporte sa valeur entière
   que si la boucle dure au moins son temps de réapparition (relevé ForeverDB pour les mobs, 5 min sinon).
6. On garde la boucle qui maximise l'or par heure.

**Meilleures zones** : calculer la vraie boucle de chaque farm de chaque zone prendrait plusieurs minutes.
Une estimation rapide (les points les plus serrés jusqu'à remplir la durée minimale) classe tous les farms ;
les 8 meilleures zones de chaque métier ont ensuite leur vraie boucle, et le top 3 vient de ces calculs.
Les nœuds rares sont corrigés : un seul **Lotus noir** est présent à la fois par zone, et il revient en
45 min environ (ForeverDB n'a pas de temps de réapparition pour les nœuds).

Les distances sont **à vol d'oiseau** (étape 1). Voir `ROADMAP.md` pour l'étape 2 (relief et eau).

## Publier une version

Le workflow `.github/workflows/release.yml` construit `FarmRouteFinder-<version>.zip` et le met dans les
**Releases** GitHub. Il vérifie d'abord la syntaxe et lance les tests hors jeu (route, traductions, filtre
« pour moi », sessions, minicarte, sources de prix, réglages) ; la version du `.toc` suit l'étiquette. Pour publier,
pousse une étiquette :

```bash
git tag v0.9.0
```

```bash
git push origin v0.9.0
```

Tu peux aussi le lancer depuis l'onglet **Actions** > **Release** > **Run workflow**, en indiquant la
version. Si la Release existe déjà, le .zip est remplacé.

## Développement (hors jeu)

Il faut Lua 5.1 et une copie de [forever-db](https://github.com/foreverfraddons/forever-db) (clone git).

```bash
lua5.1 tools/test_route.lua
```

```bash
lua5.1 tools/smoke_ingame.lua <chemin/forever-db> 1412 3
```

```bash
OPENMAP=1 LOCALE=deDE lua5.1 tools/smoke_ingame.lua <chemin/forever-db> 1412 3
```

```bash
lua5.1 tools/test_locale.lua
```

```bash
lua5.1 tools/test_player.lua
```

```bash
lua5.1 tools/test_sessions.lua
```

```bash
lua5.1 tools/test_minimap.lua
```

```bash
lua5.1 tools/test_prices.lua
```

```bash
lua5.1 tools/test_options.lua
```

```bash
AUCTIONATOR=1 LEVEL=30 PROFS="Herboristerie:150,Dépeçage:130" lua5.1 tools/smoke_ingame.lua <chemin/forever-db> 1412 3
```

```bash
lua5.1 tools/simulate.lua <chemin/forever-db> 1412
```

```bash
lua5.1 tools/simulate.lua <chemin/forever-db> 1412 herb Peacebloom Horde route.svg
```

- `test_route.lua` : tests du moteur de route (boucle sans croisement, durée minimale, choix de l'amas
  riche, etc.).
- `smoke_ingame.lua` : charge tout l'addon avec une API WoW simulée et les vraies données, ouvre la liste,
  active des routes, fait tourner le calcul et le classement des meilleures zones. Variables : `LOCALE`,
  `OPENMAP=1`, `AUCTIONATOR=1` (scan simulé), `LEVEL` et `PROFS` (personnage).
- `test_locale.lua` : mêmes clés et mêmes formats dans les 7 langues.
- `test_player.lua` : profil du personnage et règles du filtre « pour moi ».
- `test_sessions.lua` : détection des sessions de farm (récolte, kill, dépeçage, coffre ignoré, changement
  de zone, pause, seuils) et lignes de l'historique.
- `test_minimap.lua` : tracé sur la minicarte (découpe au bord, rotation, zoom).
- `test_options.lua` : page de réglages (3 systèmes d'options, curseurs, recalcul unique, réinitialisation)
  et position du bouton de la minicarte.
- `test_prices.lua` : ordre des sources de prix, Forever Profiteer simulé (repli, erreurs, mises à jour).
- `simulate.lua` : liste les farms d'une carte (`uiMap`), ou calcule une boucle et l'exporte en SVG.
  Hors jeu, les prix sont approximés (prix marchand × 4).
