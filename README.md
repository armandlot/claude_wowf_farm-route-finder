# Nae's Farm Finder — WoW Forever

An addon for **World of Warcraft: Forever** (Interface 16001). On a zone map, a **Farm** dropdown lists every
farm available in that zone:

- **Herbalism**
- **Mining**
- **Skinning**
- **Targeted mobs** (looted gold + drops, from the loot tables)

Tick a farm and the addon draws **the loop that earns the most gold per hour**. A loop lasts at least
6 minutes (adjustable), so you stay under ~10 layer changes per hour. You can tick several farms: the routes
are **overlaid**, each in its own colour, with their estimates under the dropdown. Routes are never mixed.

The addon also gives you:

- a **zone picker** in the dropdown (your current zone by default);
- the **best farming zones right now**: top 3 per gathering profession and for targeted mobs, limited by
  default to what your character can do (**"for me"** filter: professions, skill, level);
- the loop of your zone on the **minimap**;
- **farm sessions**: your real gold per hour, measured while you farm, with a **history** that compares the
  gold per hour at the time with the same loot at today's prices;
- a **settings page** (Game Menu > Options > AddOns) and a **minimap button**;
- prices read in game from **TSM**, **Forever Profiteer** (refreshed every hour) or **Auctionator**, with
  the date of the prices in the tooltips.

**Hover a point** on the map to see what to look for there: the herb, the vein or the mob (with its level),
the stop number in the loop, the expected gain and the possible loot with its chances and prices.

**Languages:** the interface follows the client language. It is translated into English, French, German,
Spanish, Italian, Portuguese (Brazil) and Russian; other languages fall back to English. Herb, ore and mob
names come from ForeverDB_Locales, shipped with ForeverDB. Item and zone names come from the game.

## Installation

1. Install **ForeverDB** (CurseForge project `forever-db`). It is the database that provides the gathering
   nodes, spawns, skinning and loot tables of WoW Forever. The addon loads it only when you open the
   dropdown (it uses ~60 MB of memory).
2. Copy the `naefarmfinder/` folder into the `Interface/AddOns` folder of your WoW Forever client.
3. Optional, for prices: **TradeSkillMaster** (with the TSM app), **Forever Profiteer** (with its desktop
   app for EU prices refreshed every hour) and/or **Auctionator**. Without them, the addon uses the
   ForeverDB_Full auction house records if that addon is loaded, then vendor prices.
4. Optional: **OpenMap** (stitched world map), see below.

> **Upgrading from Farm Route Finder:** the folder and saved variables were renamed. Delete the old
> `FarmRouteFinder` folder. To keep your settings and session history, in
> `WTF/Account/<account>/SavedVariables/`, copy `FarmRouteFinder.lua` to `naefarmfinder.lua` and replace
> `FarmRouteFinderDB` with `NaesFarmFinderDB` inside it, with the game closed.

## Usage

Open the map, click **Farm: <zone>** in the top-right corner, pick a category and tick one or more farms.
Known spawns show as small pale dots, the loop as a solid line.

- **Zone**: the dropdown covers the zone shown on the map, or your current zone when the map shows a
  continent. The **Zone** submenu lets you pick another one (your current zone first, then by continent):
  the map moves there. Browsing the map also changes the dropdown's zone.
- **Minimap** (on by default): the routes ticked for the zone you are in also show on the minimap, around
  you: the loop as a solid line, its stops as thin hollow circles, and the known spawns as fainter
  circles, so the minimap's node icons stay visible inside them. The drawing follows the zoom
  (outdoors and indoors), a rotating minimap and square minimaps, and stops at the edge. Turn it off in the
  dropdown ("Show on the minimap") or with `/frf minimap`.
- **Settings**: *Game Menu > Options > AddOns > Nae's Farm Finder*, the addon's minimap button (left click),
  the "Settings" entry of the **Farm** dropdown, or `/frf options`. It holds the display options (routes,
  minimap, button, "for me" filter, skinning), the price source and the TSM price string, and the sliders
  used by the calculation (mount, loop length, time per node and per mob, occupied spawns, items per
  gather, detour), plus a "Restore defaults" button. Each change recomputes the routes and the ranking.
- **Minimap button**: left click, settings; right click, session history; drag it along the edge to move
  it. Hide it in the settings or with `/frf button`.
- **For me** (on by default): the addon reads your character's level and gathering professions (herbalism,
  mining, skinning, with their rank). The ranking keeps only what you can do: nodes within your skill (or,
  failing that, the zone level), mob skins you can skin, mobs at most 2 levels above you. In a zone's list,
  what is out of reach stays visible, greyed out, with what is missing in red. Turn it off in the dropdown
  ("Only what I can farm") or with `/frf filter`. The ranking is redone when you gain a level or skill.
- **Best zones right now**: hover the **Farm** button to see the top 3 zones per profession (herbalism,
  mining, skinning) and for targeted mobs (elites excluded), in gold per hour. The **Best zones** submenu
  holds the same list: a click opens the zone and draws the route. The ranking is computed in the
  background (about twenty seconds the first time), then redone every 30 minutes, when you change a
  setting, when new prices arrive, or when a farm becomes available to your character (not at every skill
  point).
- **Performance**: all calculations run in the background, at most 4 ms per frame, in small steps (no
  step should take more than a frame). After new prices, the routes shown stay visible while they are
  recomputed. The minimap is only redrawn when you move, turn or zoom. `/frf perf` shows the longest
  calculation step and the memory used, if you notice stutters.

Commands can be typed in English or French, whatever the client language. `/nff` works as well as `/frf`.

| Command | French alias | Effect |
|---|---|---|
| `/frf` | | help and current settings |
| `/frf mount 60` | `monture` | mount speed bonus in % (0 = on foot, 60, 100) |
| `/frf loop 6` | `boucle` | minimum loop length, in minutes |
| `/frf price auto` | `prix` | price source: `auto`, `tsm`, `fp`, `auctionator`, `fdb`, `vendor` |
| `/frf tsm DBMarket` | | TSM price source (any valid TSM price string) |
| `/frf gather 5` / `/frf kill 25` | `recolte` / `combat` | seconds spent per node / per mob |
| `/frf occupancy 0.5` | `occupation` | share of herb/ore spawn points occupied at any given time |
| `/frf skin on` | `depecage` | adds the skinning value to mob farms |
| `/frf filter` | `filtre` | "for me" filter: toggle (`on`, `off`) |
| `/frf minimap` | `minicarte` | show / hide your zone's loop on the minimap |
| `/frf history` | `historique` | farm session history window |
| `/frf options` | `reglages` | settings page |
| `/frf button` | `bouton` | show / hide the minimap button |
| `/frf detail` | | gain details (items, chances, prices and their source) of the routes shown |
| `/frf fpinfo` | | dates found in Forever Profiteer's data (to check the price date) |
| `/frf perf` | | performance report: longest calculation steps and memory used |
| `/frf show` | `afficher` | show / hide the routes |
| `/frf clear` | `effacer` | remove the routes from the map shown |

## Using it with OpenMap

The addon also works with [OpenMap](https://www.curseforge.com/wow/addons/openmap), the stitched map of
WoW Forever:

- Routes are drawn on the stitched map, including those of neighbouring regions when they are in view.
- The **Farm** dropdown and the summary cover the region **at the centre of the view**.
- OpenMap's menu has a **Farm routes** toggle (section *Nae's Farm Finder*) that you can pin to OpenMap's
  button bar. Left click: show / hide the routes. Right click: open the list of the region's farms.
- In combat, OpenMap shows its own view over Blizzard's map: routes are hidden there until combat ends.

## Where the data comes from

| Need | Source | How |
|---|---|---|
| Gathering nodes, mob spawns, skinning, gold per mob, loot tables, respawn times, zone outlines | [ForeverDB](https://github.com/foreverfraddons/forever-db) (GPL-3.0): Forever client data, QuestieDB (Forever), VMaNGOS/cMaNGOS and player records on Forever | read **in game**; nothing is copied into this addon |
| Auction house prices | TSM (`TSM_API`), then [Forever Profiteer](https://github.com/glides/forever-profiteer-releases), then Auctionator (`Auctionator.API.v1`) | read **in game**; nothing is copied (Forever Profiteer is "All Rights Reserved") |
| Fallback prices | ForeverDB_Full auction house records | only if ForeverDB_Full is already loaded |
| Floor | vendor sell price | game API, otherwise ForeverDB |

The price used is `max(AH price − 5% cut, vendor price)`. When you pick a source by hand, only that source
is tried, then the vendor price.

### Hourly prices with Forever Profiteer

With the **Forever Profiteer** addon and its desktop app (Windows) running, your EU auction house prices
are refreshed every hour; they reach the game when you log in or `/reload`. Nae's Farm Finder reads them in
game (source `fp`, right after TSM in `auto` mode) and recomputes routes and ranking when Forever Profiteer
announces new prices or the end of a scan.

Forever Profiteer has no documented public API: the addon uses the same functions as other addons
(`ForeverProfiteer.Prices.Sell`, otherwise `Analyzer.SaleAt`). Every call is protected, and if they change,
the next source (Auctionator...) takes over.

### Updating prices with Auctionator

With [Auctionator](https://www.curseforge.com/wow/addons/auctionator) installed, scan at the auction house
(full scan, or plain searches). As soon as its price database changes, the addon notes the time, clears its
cached prices and recomputes the routes shown and the best-zone ranking (a few seconds after the scan
ends). Nothing to reload.

### Price dates

The tooltips (**Farm** button and map points) show the **date of the prices**:

- Auctionator: time of the last scan seen by the addon (before the first one, the age of Auctionator's
  prices);
- Forever Profiteer: the date found in its data, or the time of its last update seen in game.
  `/frf fpinfo` lists the dates found in its data.

## Blizzard's rules

The addon follows the addon rules: it **only displays** information. It automates no action (movement,
targeting, gathering), does not reach the internet (that is impossible in game), is free and its code is
not obfuscated. External data comes from open databases. Wowhead is not scraped: its terms forbid it.

## Farm sessions and history

The addon measures what you really earn, from game events (read only):

- **Start**: at the first farm loot in a zone: a gather (herb, ore: recognised by the gathering spell
  cast), a skinning, or the loot of a killed mob. Chests and other objects do not count.
- **End**: when you leave the zone (the whole zone on the map, such as Desolace or Silithus, not a subzone)
  for more than 2 minutes, or after 15 min without loot. A short trip into the next zone (border, cave)
  does not cut the session. The chat message says why the session ended. The end time is that of the **last loot**
  (travel to another zone does not count). A `/reload` or a relog in the same zone does not cut the
  session.
- **Kept** only with at least 5 min (from first to last loot) and 5 loots.
- **Content**: items received (loot messages, in the client language) with their price at farm time, and
  the gold looted.
- In dungeons, the game hides some values from addons: those loots are simply ignored.

The **History** window (**Farm** dropdown > "Farm session history", `/frf history`, or right click on the
minimap button) has two tabs:

- **Sessions**: date, zone, activity (type and main target), duration, **gold/h at the time**, **gold/h
  now** (the same loot at today's prices) and the difference. Click a header to sort, right-click a session
  to delete it.
- **Ranking**: your farms (same zone, same activity, same target) with the number of sessions, total time,
  best session and average at current prices.

## How the loop is chosen

1. Each spawn is worth its **expected value**. For gathering: chance × quantity × price of each item of the
   node, × share of occupied spawns. For a mob: average gold + Σ drop chance × price (+ skinning if on).
2. Spawns less than 30 yards apart are merged.
3. Around the richest spots, groups of points of growing size are tried. Each tour is built by convex hull
   and cheapest insertion, then 2-opt removes crossings: the loop is therefore simple.
4. Points whose detour costs more than they earn are removed, as long as the loop still lasts the minimum
   length.
5. Calculation: `duration = distance × 1.25 / speed + time per point`. A point only earns its full value if
   the loop lasts at least its respawn time (ForeverDB record for mobs, 5 min otherwise).
6. The loop with the best gold per hour is kept.

**Best zones**: computing the real loop of every farm of every zone would take several minutes. A quick
estimate (the tightest points until the minimum length is filled) ranks all farms; the 8 best zones of each
profession then get their real loop, and the top 3 comes from those. Rare nodes are corrected: only one
**Black Lotus** is up at a time per zone, and it comes back in about 45 min (ForeverDB has no respawn time
for nodes).

Distances are **straight lines** (step 1). See `ROADMAP.md` (in French) for step 2 (terrain and water).

## Publishing a release

The `.github/workflows/release.yml` workflow builds `naefarmfinder-<version>.zip` and attaches it to the
GitHub **Releases**. It first checks the syntax and runs the offline tests (route, translations, "for me"
filter, sessions, minimap, price sources, settings); the `.toc` version follows the tag. Run it from the
**Actions** tab > **Release** > **Run workflow**, giving the version, or push a tag:

```bash
git tag v1.0.0
```

```bash
git push origin v1.0.0
```

If the release already exists, the .zip is replaced.

## Development (offline)

You need Lua 5.1 and a copy of [forever-db](https://github.com/foreverfraddons/forever-db) (git clone).

```bash
lua5.1 tools/test_route.lua
```

```bash
lua5.1 tools/smoke_ingame.lua <path/forever-db> 1412 3
```

```bash
OPENMAP=1 LOCALE=deDE lua5.1 tools/smoke_ingame.lua <path/forever-db> 1412 3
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
AUCTIONATOR=1 LEVEL=30 PROFS="Herboristerie:150,Dépeçage:130" lua5.1 tools/smoke_ingame.lua <path/forever-db> 1412 3
```

```bash
lua5.1 tools/simulate.lua <path/forever-db> 1412
```

```bash
lua5.1 tools/simulate.lua <path/forever-db> 1412 herb Peacebloom Horde route.svg
```

- `test_route.lua`: route engine tests (loop without crossings, minimum length, choice of the rich cluster,
  etc.).
- `smoke_ingame.lua`: loads the whole addon with a simulated WoW API and the real data, opens the dropdown,
  turns routes on, runs the calculation and the best-zone ranking, and fails if a calculation step is long
  enough to freeze the game. Variables: `LOCALE`, `OPENMAP=1`,
  `AUCTIONATOR=1` (simulated scan), `LEVEL` and `PROFS` (character).
- `test_locale.lua`: same keys and same formats in the 7 languages.
- `test_player.lua`: character profile and "for me" filter rules.
- `test_sessions.lua`: farm session detection (gather, kill, skinning, ignored chest, zone change, pause,
  thresholds, hidden dungeon values) and history rows.
- `test_minimap.lua`: minimap drawing (clipping at the edge, rotation, zoom, hollow circles, no redraw
  while standing still).
- `test_options.lua`: settings page (3 options systems, sliders, single recompute, reset) and minimap
  button position.
- `test_prices.lua`: price source order, simulated Forever Profiteer (fallback, errors, updates, price date).
- `simulate.lua`: lists the farms of a map (`uiMap`), or computes a loop and exports it as SVG. Offline,
  prices are approximated (vendor price × 4).

## License

[MIT](LICENSE). Game data is read in game from ForeverDB (GPL-3.0) and is not part of this addon.
