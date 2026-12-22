-- Sessions de farm : enregistre ce que tu ramasses vraiment, pour mesurer ton or par heure réel.
-- Lecture seule des événements du jeu (sorts lancés, fenêtres de butin, messages de butin, argent).
--
-- Une session démarre au premier butin de farm dans une zone : récolte (herbe, minerai), dépeçage, ou
-- butin d'un mob tué. Les coffres et autres objets du décor ne comptent pas.
-- Elle se termine quand tu quittes la zone (la grande zone de la carte, pas une sous-zone) pendant plus de
-- 2 min, ou après 15 min sans butin ; sa fin est l'heure du dernier butin. Un passage bref dans la zone
-- voisine (frontière, grotte) ne la coupe pas. Elle n'est gardée qu'avec au moins 5 min (du premier au dernier butin) et 5 butins.
-- Chaque objet est enregistré avec son prix au moment du farm, pour comparer plus tard avec les prix actuels.
local _, ns = ...
local S = {}
ns.Sessions = S

S.GAP = 900        -- secondes sans butin qui terminent une session
S.AWAY = 120       -- secondes passées hors de la zone qui terminent une session
S.MIN_TIME = 300   -- durée minimale d'une session gardée
S.MIN_LOOTS = 5    -- nombre minimal de butins
S.MAX_KEEP = 500   -- sessions gardées au plus (les plus anciennes partent)
local CAST_WINDOW = 10 -- secondes entre le début d'un sort de récolte et l'ouverture du butin
local LOOT_GRACE = 2   -- secondes après la fermeture du butin pendant lesquelles on compte encore ce qui arrive

-- sorts de récolte (tous rangs) : herboristerie, minage, dépeçage
local GATHER_SPELLS = {
  herb = { 2366, 2368, 3570, 11993 },
  ore = { 2575, 2576, 3564, 10248 },
  skin = { 8613, 8617, 8618, 10768 },
}
local spellById, spellByName
local function SpellKind(spellID)
  if not spellById then
    spellById, spellByName = {}, {}
    local getName = (C_Spell and C_Spell.GetSpellName) or (GetSpellInfo and function(id) return (GetSpellInfo(id)) end)
    for kind, ids in pairs(GATHER_SPELLS) do
      for _, id in ipairs(ids) do
        spellById[id] = kind
        local n = getName and getName(id)
        if n then spellByName[n] = kind end
      end
    end
  end
  if spellById[spellID] then return spellById[spellID] end
  local getName = (C_Spell and C_Spell.GetSpellName) or (GetSpellInfo and function(id) return (GetSpellInfo(id)) end)
  local n = spellID and getName and getName(spellID)
  return n and spellByName[n]
end

local function DB() return ns.Settings() end
local function Now() return time() end

-- « Creature-0-1-2-3-1234-0000 » -> "c1234" ; « GameObject-... » -> "o1234"
local function GuidKey(guid)
  guid = ns.Clean(guid)
  if type(guid) ~= "string" then return nil, nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  if kind == "Creature" or kind == "Vehicle" then return "c" .. id, "creature" end
  if kind == "GameObject" then return "o" .. id, "object" end
  return nil, kind
end

-- session en cours ----------------------------------------------------------------------------------

local function NewSession(uiMap, now)
  return {
    start = now, last = now, uiMap = uiMap,
    char = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?"),
    loots = 0, money = 0, items = {}, prices = {}, kinds = {}, sources = {},
  }
end

-- valeur d'une session (cuivre) : aux prix du moment du farm ("then") ou aux prix actuels ("now")
function S.Value(s, when)
  local v = s.money or 0
  for item, qty in pairs(s.items) do
    local p = s.prices[item]
    if when == "now" then p = ns.Prices.Get(item) or p end
    v = v + qty * (p or 0)
  end
  return v
end

function S.Rate(s, when)
  local d = (s.stop or s.last) - s.start
  if d <= 0 then return 0 end
  return S.Value(s, when) / d * 3600
end

-- termine la session en cours ; la garde si elle a assez de données
-- reason = "gap" (pas de butin depuis 15 min) ou "zone" (zone quittée) ; to = la nouvelle zone
local function Reason(cur, reason, to)
  if reason == "zone" then return string.format(ns.L.END_ZONE, S.ZoneName(cur.uiMap), S.ZoneName(to)) end
  if reason == "gap" then return ns.L.END_GAP end
  return ""
end

function S.Finish(reason, to)
  local db = DB()
  local cur = db.currentSession
  if not cur then return end
  db.currentSession = nil
  cur.away = nil
  cur.stop = cur.last
  local dur = cur.stop - cur.start
  if dur < S.MIN_TIME or cur.loots < S.MIN_LOOTS then
    ns.Print(string.format(ns.L.SESSION_SHORT, S.Duration(dur), cur.loots) .. Reason(cur, reason, to))
    return
  end
  -- prix encore inconnus au moment du butin (objet pas encore chargé)
  for item in pairs(cur.items) do
    if not cur.prices[item] then cur.prices[item] = ns.Prices.Get(item) end
  end
  -- activité principale : le type et la cible les plus fréquents
  local best
  for key, src in pairs(cur.sources) do
    if not best or src.n > best.n then best = src; best.key = key end
  end
  cur.mainKind, cur.mainKey, cur.mainName = best.kind, best.key, best.name
  cur.value = S.Value(cur, "then")
  cur.rate = cur.value / dur * 3600
  table.insert(db.sessions, cur)
  while #db.sessions > S.MAX_KEEP do table.remove(db.sessions, 1) end
  ns.Print(string.format(ns.L.SESSION_SAVED, S.ZoneName(cur.uiMap), S.Duration(dur), ns.Money(cur.rate))
    .. Reason(cur, reason, to))
  if S.onChange then S.onChange() end
end

-- la session en cours, terminée d'abord si elle a expiré (pause trop longue ou autre zone)
-- la session en cours, après avoir vérifié qu'elle n'est pas finie (15 min sans butin, ou zone quittée
-- depuis plus de S.AWAY secondes)
function S.Current()
  local cur = DB().currentSession
  if not cur then return nil end
  local now = Now()
  if now - cur.last > S.GAP then S.Finish("gap"); return nil end
  local z = ns.Player.Zone()
  if z and z ~= cur.uiMap then
    if not cur.away then
      cur.away = now
      -- revérifier quand le délai sera passé, même sans autre événement
      if C_Timer and C_Timer.After then C_Timer.After(S.AWAY + 1, function() S.Current() end) end
    end
    if now - cur.away >= S.AWAY then S.Finish("zone", z); return nil end
  elseif z then
    cur.away = nil -- revenu dans la zone : la session continue
  end
  return cur
end

-- un butin de farm : kind = herb | ore | skin | kill, key = "o123" / "c123", name = nom affiché
function S.Loot(kind, key, name)
  local uiMap = ns.Player.Zone()
  if not uiMap then return end
  local db = DB()
  local now = Now()
  local cur = S.Current()
  if not cur then cur = NewSession(uiMap, now); db.currentSession = cur end
  cur.loots = cur.loots + 1
  cur.last = now
  cur.kinds[kind] = (cur.kinds[kind] or 0) + 1
  key = key or (kind .. ":" .. tostring(name))
  local src = cur.sources[key] or { n = 0, kind = kind }
  src.n = src.n + 1
  src.name = src.name or name
  cur.sources[key] = src
  if S.onChange then S.onChange() end
end

function S.AddItem(item, qty)
  local cur = DB().currentSession
  if not cur then return end
  cur.items[item] = (cur.items[item] or 0) + qty
  if not cur.prices[item] then cur.prices[item] = ns.Prices.Get(item) end
end

function S.AddMoney(c)
  local cur = DB().currentSession
  if cur and c > 0 then cur.money = cur.money + c end
end

-- noms et durées ---------------------------------------------------------------------------------------

function S.ZoneName(uiMap)
  local mi = uiMap and C_Map.GetMapInfo(uiMap)
  return (mi and mi.name) or tostring(uiMap)
end

function S.Duration(sec)
  sec = math.max(0, math.floor(sec + 0.5))
  if sec >= 3600 then return string.format(ns.L.DURATION_H, math.floor(sec / 3600), math.floor(sec / 60) % 60) end
  return string.format(ns.L.DURATION_M, math.floor(sec / 60))
end

function S.Activity(s)
  local kind = s.mainKind == "kill" and "mob" or s.mainKind
  return (kind and ns.L["KIND_" .. kind] or "?") .. " — " .. (s.mainName or "?")
end

-- événements -----------------------------------------------------------------------------------------

local cast    -- dernier sort de récolte lancé : { kind, target, at }
local ctx     -- butin en cours : { kind, open, closedAt, money }

-- « Vous recevez le butin : %s. » -> motif Lua
local lootPatterns
local function LootPatterns()
  if lootPatterns then return lootPatterns end
  lootPatterns = {}
  local function add(fmt, multiple)
    if type(fmt) ~= "string" then return end
    local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    lootPatterns[#lootPatterns + 1] = { "^" .. p .. "$", multiple }
  end
  add(LOOT_ITEM_SELF_MULTIPLE, true)
  add(LOOT_ITEM_PUSHED_SELF_MULTIPLE, true)
  add(LOOT_ITEM_SELF, false)
  add(LOOT_ITEM_PUSHED_SELF, false)
  return lootPatterns
end

local function LootWindow()
  return ctx and (ctx.open or (ctx.closedAt and GetTime() - ctx.closedAt <= LOOT_GRACE))
end

local handlers = {}

function handlers.UNIT_SPELLCAST_SENT(unit, target, _, spellID)
  if unit ~= "player" then return end
  local kind = SpellKind(spellID)
  if kind then cast = { kind = kind, target = target, at = GetTime() } end
end

function handlers.LOOT_OPENED()
  local guid = ns.Clean(GetLootSourceInfo and GetLootSourceInfo(1))
  if not guid and UnitGUID then guid = ns.Clean(UnitGUID("target")) end
  local key, what = GuidKey(guid)
  local kind, name
  if cast and GetTime() - cast.at <= CAST_WINDOW then
    kind, name = cast.kind, cast.target
  elseif what == "creature" then
    kind = "kill"
    if guid and UnitGUID and ns.Clean(UnitGUID("target")) == guid then name = ns.Clean(UnitName("target")) end
  end
  cast = nil
  if not kind then ctx = nil; return end -- coffre, objet de quête... : pas du farm
  if not name and key and ForeverDB then
    local id = tonumber(key:sub(2))
    local r = key:sub(1, 1) == "c" and ForeverDB.npc[id] or ForeverDB.obj and ForeverDB.obj[id]
    name = r and r[1]
  end
  if type(name) ~= "string" then name = nil end
  ctx = { kind = kind, open = true, money = GetMoney() }
  S.Loot(kind, key, name or "?")
end

function handlers.LOOT_CLOSED()
  if ctx then ctx.open = false; ctx.closedAt = GetTime() end
end

function handlers.PLAYER_MONEY()
  local m = GetMoney()
  if LootWindow() then S.AddMoney(m - ctx.money) end
  if ctx then ctx.money = m end
end

function handlers.CHAT_MSG_LOOT(msg)
  if not LootWindow() or type(msg) ~= "string" then return end
  for _, p in ipairs(LootPatterns()) do
    local link, qty = msg:match(p[1])
    if link then
      local item = tonumber(link:match("item:(%d+)"))
      if item then S.AddItem(item, tonumber(p[2] and qty or 1) or 1) end
      return
    end
  end
end

local function CheckZone() S.Current() end
handlers.ZONE_CHANGED_NEW_AREA = CheckZone
handlers.PLAYER_ENTERING_WORLD = CheckZone

-- les arguments secrets (donjons) deviennent nil : on ne les lit jamais
local function Clean4(a, b, c, d) return ns.Clean(a), ns.Clean(b), ns.Clean(c), ns.Clean(d) end

function S.OnEvent(event, ...)
  local h = handlers[event]
  if h then h(Clean4(...)) end
end

function S.Init()
  local db = DB()
  db.sessions = db.sessions or {}
  local f = CreateFrame("Frame")
  for event in pairs(handlers) do f:RegisterEvent(event) end
  f:SetScript("OnEvent", function(_, event, ...) S.OnEvent(event, ...) end)
  S.Current() -- une session laissée par la dernière connexion est terminée si elle a expiré
end

return S
