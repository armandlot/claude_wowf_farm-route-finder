-- Fait le lien entre les données, les prix et le moteur de route ; calcule les routes en tâche de fond
-- (quelques millisecondes par image) pour ne jamais figer le jeu.
local _, ns = ...
local Planner = {}
ns.Planner = Planner

local results = {}   -- [uiMap .. "|" .. farmKey] = résultat
local queue = {}     -- tâches en attente : { id, fn, done }
local running
local gen = 0        -- change à chaque Invalidate : un calcul lancé avant est jeté
local BUDGET_MS = 4  -- millisecondes de calcul par image, au plus (une image dure 16 ms à 60 i/s)

-- mesures pour /frf perf : plus longue étape de calcul, étapes trop longues, préparations hors tâche de fond
local perf = { maxStep = 0, maxStepId = "", slowSteps = 0, steps = 0, maxZone = 0, maxZoneId = "", syncZones = 0 }
Planner.perf = perf

local ranking        -- classement des meilleures zones { at, list = { herb = {...}, ... } }
local rankProgress = { 0, 0 }

local previous = {}  -- routes d'avant une mise à jour des prix : affichées en attendant les nouvelles

function Planner.Invalidate()
  results, previous = {}, {}
  ranking = nil
  gen = gen + 1
  ns.Prices.Reset()
end

-- nouveaux prix : les routes sont recalculées en tâche de fond, les anciennes restent affichées en
-- attendant ; le classement est marqué périmé et ne sera refait qu'à la prochaine consultation
function Planner.PricesChanged()
  for id, r in pairs(results) do previous[id] = r end
  results = {}
  gen = gen + 1
  ns.Prices.Reset()
  if ranking then ranking.dirty = true end
end

function Planner.Result(uiMap, farmKey)
  local id = uiMap .. "|" .. farmKey
  local r = results[id]
  if r == nil then r = previous[id] end
  return r
end

-- les farms d'une zone si elles sont déjà prêtes (aucun calcul : pour l'affichage courant)
function Planner.ZoneIfReady(uiMap) return ns.Data.Peek(uiMap, UnitFactionGroup("player")) end

-- les farms d'une zone ; yield : dans une tâche de fond, le calcul est découpé sur plusieurs images
function Planner.Zone(uiMap, yield)
  local D = ns.DB()
  if not D then return nil end
  local t = debugprofilestop and debugprofilestop()
  local z = ns.Data.Zone(D, uiMap, { faction = UnitFactionGroup("player"), yield = yield })
  if t and not yield then
    local ms = debugprofilestop() - t
    if ms > 16 then perf.syncZones = perf.syncZones + 1 end
    if ms > perf.maxZone then perf.maxZone, perf.maxZoneId = ms, tostring(uiMap) end
  end
  return z
end

function Planner.FindFarm(z, farmKey)
  local kind = farmKey:match("^(%a+):")
  for _, f in ipairs((kind and z.farms[kind]) or {}) do
    if f.key == farmKey then return f end
  end
end

local function IsGather(f) return f.kind == "herb" or f.kind == "ore" end

-- Nœuds rares : bien moins de nœuds présents à la fois que de points d'apparition connus.
-- ForeverDB n'a pas de temps de réapparition pour les nœuds : valeurs connues du jeu d'origine
-- (un Lotus noir à la fois par zone, qui revient en 45 min environ). Clé = nom anglais du nœud,
-- active = nœuds présents par zone, respawn = secondes.
local RARE_NODES = {
  ["Black Lotus"] = { active = 1, respawn = 2700 },
}

-- options du moteur de route d'après les réglages
function Planner.Options(f)
  local s = ns.Settings()
  return {
    speed = 7 * (1 + s.mount / 100),
    detour = s.detour,
    handle = IsGather(f) and s.gatherTime or s.killTime,
    respawn = (RARE_NODES[f.name] and IsGather(f) and RARE_NODES[f.name].respawn)
      or ns.Data.Respawn(ForeverDB, f, IsGather(f) and s.nodeRespawn or s.mobRespawn),
    minLoop = s.minLoop * 60,
  }
end

-- valeur d'une visite (cuivre) et détail par objet
function Planner.Value(z, f)
  local s = ns.Settings()
  local per, detail = ns.Data.Value(ForeverDB, z, f, ns.Prices.Get, { stack = s.stack, withSkin = s.mobSkin })
  if IsGather(f) then
    local occ = s.occupancy
    local rare = RARE_NODES[f.name]
    if rare and f.count > 0 then occ = math.min(occ, rare.active / f.count) end
    per = per * occ
  end
  return per, detail
end

local function Job(uiMap, farmKey)
  local z = Planner.Zone(uiMap, coroutine.yield)
  local f = z and Planner.FindFarm(z, farmKey)
  if not f then return nil end
  local per, detail = Planner.Value(z, f)
  -- les objets pas encore en cache côté client n'ont pas de prix marchand : on attend leur chargement (3 s max)
  if #ns.Prices.Missing(detail) > 0 then
    local deadline = GetTime() + 3
    while #ns.Prices.Missing(detail) > 0 and GetTime() < deadline do coroutine.yield("wait") end
    ns.Prices.Forget(detail)
    per, detail = Planner.Value(z, f)
  end
  local pts = {}
  for _, p in ipairs(ns.Data.Points(z, f)) do
    pts[#pts + 1] = { x = p.x * z.map.width, y = p.y * z.map.height, v = per }
  end
  local o = Planner.Options(f)
  o.yield = coroutine.yield
  local r = ns.Route.Solve(pts, o)
  if r then
    -- retour en coordonnées carte (0-1) pour l'affichage
    for _, p in ipairs(r.points) do p.mx, p.my = p.x / z.map.width, p.y / z.map.height end
    r.perVisit, r.detail, r.farm, r.opts = per, detail, f, o
    r.all = ns.Data.Points(z, f)
    r.mapW, r.mapH = z.map.width, z.map.height -- yards : pour la minicarte
  end
  return r
end

local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self)
  local start = debugprofilestop()
  while debugprofilestop() - start < BUDGET_MS do
    if not running then
      running = table.remove(queue, 1)
      if not running then self:Hide(); return end
      running.co = coroutine.create(running.fn)
      running.gen = gen
    end
    local t0 = debugprofilestop()
    local ok, res = coroutine.resume(running.co)
    local ms = debugprofilestop() - t0
    perf.steps = perf.steps + 1
    if ms > 16 then perf.slowSteps = perf.slowSteps + 1 end
    if ms > perf.maxStep then perf.maxStep, perf.maxStepId = ms, tostring(running.id) end
    if ok and res == "wait" and coroutine.status(running.co) ~= "dead" then
      return -- on attend le serveur : on reprend à l'image suivante
    elseif not ok then
      ns.Print(string.format(ns.L.CALC_ERROR, tostring(res)))
      running = nil
    elseif coroutine.status(running.co) == "dead" then
      local job = running
      running = nil
      if job.gen == gen and job.done then job.done(res) end
    end
  end
end)

local function Queued(id)
  if running and running.id == id then return true end
  for _, j in ipairs(queue) do if j.id == id then return true end end
end

local function Enqueue(job)
  queue[#queue + 1] = job
  runner:Show()
end

-- demande le calcul d'une route ; done(résultat) est appelé quand il est prêt
function Planner.Request(uiMap, farmKey, done)
  local id = uiMap .. "|" .. farmKey
  local r = results[id]
  if r ~= nil then if done then done(r) end; return end
  if Queued(id) then return end
  Enqueue({ id = id, fn = function() return Job(uiMap, farmKey) end, done = function(res)
    results[id] = res or false
    if done then done(res) end
  end })
end

function Planner.Busy() return running ~= nil or #queue > 0 end

-- meilleures zones ------------------------------------------------------------------------------------

local RANK_KINDS = { "herb", "ore", "skin", "mob" }
local RANK_POOL = 8     -- zones vraiment calculées par métier, parmi les mieux estimées
local RANK_TOP = 3
local RANK_TTL = 1800   -- secondes : les prix bougent, on recalcule de temps en temps

-- les cartes de zone connues de ForeverDB (umap = { nom, parent, type }, type 3 = zone)
function Planner.Zones()
  local D = ns.DB()
  local out = {}
  for id, u in pairs((D and D.umap) or {}) do
    if u[3] == 3 then out[#out + 1] = { id = id, parent = u[2], name = u[1] } end
  end
  return out
end

-- Empreinte de ce dont dépend le classement côté personnage. Avec les seuils relevés au dernier classement
-- (compétences et niveaux qui débloquent un farm), elle ne change que quand un farm devient accessible,
-- pas à chaque point de compétence gagné.
local function Count(list, v)
  if not v then return -1 end
  local n = 0
  for _, t in ipairs(list) do if t <= v then n = n + 1 end end
  return n
end
local function RankSignature(thr)
  if not ns.Settings().forMe then return "all" end
  local p = ns.Player.Profile()
  if not thr then return ns.Player.Signature(p) end
  return string.format("%d:%d:%d:%d", Count(thr.level, p.level), Count(thr.herb, p.herb), Count(thr.ore, p.ore),
    Count(thr.skin, p.skin))
end

-- seuils de compétence et de niveau des farms (ensembles), triés en listes à la fin
local function AddThresholds(thr, f)
  local above = ns.Player.MAX_ABOVE
  if f.kind == "herb" or f.kind == "ore" then
    if (f.skill or 0) > 0 then thr[f.kind][f.skill] = true
    elseif f.zoneLv then thr.level[f.zoneLv - above] = true end
  else
    if f.minLv then thr.level[f.minLv - above] = true end
    if f.kind == "skin" then thr.skin[ns.Player.SkinSkill(f.maxLv or f.minLv or 1)] = true end
  end
end
local function SortedThresholds(thr)
  local out = {}
  for k, set in pairs(thr) do
    local l = {}
    for v in pairs(set) do l[#l + 1] = v end
    table.sort(l)
    out[k] = l
  end
  return out
end

local function RankJob()
  local D = ForeverDB
  local zones = Planner.Zones()
  local faction = UnitFactionGroup("player")
  -- filtre « pour moi » : seulement ce que le personnage peut récolter, dépecer ou tuer
  local me = ns.Settings().forMe and ns.Player.Profile()
  rankProgress[1], rankProgress[2] = 0, #zones
  -- 1. toutes les zones et leurs farms ; on demande au serveur les objets inconnus du client
  local scanned, items, seenItem = {}, {}, {} -- items : un exemplaire de chaque objet
  local thr = { level = {}, herb = {}, ore = {}, skin = {} }
  for i, zi in ipairs(zones) do
    local z = ns.Data.Zone(D, zi.id, { faction = faction, yield = coroutine.yield, noCache = true })
    if z then
      local farms = {}
      for _, kind in ipairs(RANK_KINDS) do
        for _, f in ipairs(z.farms[kind]) do
          AddThresholds(thr, f)
          -- mobs ciblés : pas d'élites (le temps par mob compté ne vaut que pour des mobs tués en solo)
          if not (kind == "mob" and f.elite) and (not me or ns.Player.Can(f, me)) then
            farms[#farms + 1] = f
          end
        end
      end
      if #farms > 0 then scanned[#scanned + 1] = { id = zi.id, z = z, farms = farms } end
      for n, f in ipairs(farms) do
        local _, detail = Planner.Value(z, f)
        for _, d in ipairs(detail) do
          if not seenItem[d.item] then seenItem[d.item] = true; items[#items + 1] = d end
        end
        if n % 8 == 0 then coroutine.yield() end
      end
    end
    rankProgress[1] = i
    coroutine.yield()
  end
  -- objets pas encore connus du client : on les demande au serveur et on attend (5 s au plus), en
  -- vérifiant par paquets pour ne pas dépasser le budget d'une image
  local function MissingChunked(list)
    local out = {}
    for i = 1, #list, 200 do
      local part = {}
      for j = i, math.min(i + 199, #list) do part[#part + 1] = list[j] end
      for _, it in ipairs(ns.Prices.Missing(part)) do out[#out + 1] = { item = it } end
      coroutine.yield()
    end
    return out
  end
  local missing = MissingChunked(items)
  local deadline = GetTime() + 5
  while #missing > 0 and GetTime() < deadline do
    coroutine.yield("wait")
    missing = MissingChunked(missing)
  end
  ns.Prices.Forget(items)
  seenItem = nil
  -- 2. estimation rapide de chaque farm
  local cand = { herb = {}, ore = {}, skin = {}, mob = {} }
  for _, s in ipairs(scanned) do
    for _, f in ipairs(s.farms) do
      local per = Planner.Value(s.z, f)
      local pts = {}
      for _, p in ipairs(ns.Data.Points(s.z, f)) do
        pts[#pts + 1] = { x = p.x * s.z.map.width, y = p.y * s.z.map.height, v = per }
      end
      local o = Planner.Options(f)
      o.yield = coroutine.yield
      local e = per > 0 and ns.Route.Estimate(pts, o)
      if e then table.insert(cand[f.kind], { uiMap = s.id, farm = f, est = e.rate }) end
      coroutine.yield() -- un farm à la fois : une zone riche en mobs dépasserait le budget d'une image
    end
  end
  scanned = nil
  -- 3. vraie boucle pour les mieux estimées (le meilleur farm de chaque zone), puis le classement
  local list = {}
  for _, kind in ipairs(RANK_KINDS) do
    local l = cand[kind]
    table.sort(l, function(a, b) return a.est > b.est end)
    local seen, pool = {}, {}
    for _, e in ipairs(l) do
      if not seen[e.uiMap] then seen[e.uiMap] = true; pool[#pool + 1] = e end
      if #pool >= RANK_POOL then break end
    end
    local kept = {}
    for _, e in ipairs(pool) do
      local id = e.uiMap .. "|" .. e.farm.key
      local r = results[id]
      if r == nil then r = Job(e.uiMap, e.farm.key) or false; results[id] = r end
      if r and not r.short and r.rate > 0 then
        kept[#kept + 1] = { uiMap = e.uiMap, key = e.farm.key, farm = r.farm, rate = r.rate, time = r.time }
      end
    end
    table.sort(kept, function(a, b) return a.rate > b.rate end)
    for i = #kept, RANK_TOP + 1, -1 do kept[i] = nil end
    list[kind] = kept
  end
  -- métiers que le personnage n'a pas (avec le filtre)
  list.missing = {}
  if me then for _, kind in ipairs({ "herb", "ore", "skin" }) do list.missing[kind] = not me[kind] end end
  list.thresholds = SortedThresholds(thr)
  return list
end

-- le classement des meilleures zones (nil tant qu'il n'est pas prêt), et l'avancement (zones lues, total)
function Planner.Ranking()
  if ranking and (ranking.dirty or GetTime() - ranking.at > RANK_TTL or ranking.sig ~= RankSignature(ranking.thr)) then
    ranking.stale = true
  end
  return ranking and ranking.list, rankProgress[1], rankProgress[2]
end
Planner.RANK_KINDS = RANK_KINDS

-- lance le classement s'il manque ou date ; done() est appelé quand il est prêt
function Planner.RequestRanking(done)
  Planner.Ranking() -- met à jour l'état « périmé »
  if ranking and not ranking.stale then return end
  if Queued("rank") or not ns.DB() then return end
  rankProgress[1], rankProgress[2] = 0, #Planner.Zones()
  Enqueue({ id = "rank", fn = RankJob, done = function(list)
    local thr = list and list.thresholds
    ranking = { at = GetTime(), list = list or {}, thr = thr, sig = RankSignature(thr) }
    if done then done() end
  end })
end
