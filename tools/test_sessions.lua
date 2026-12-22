-- Tests des sessions de farm et de l'historique, avec l'API du jeu simulée (pas besoin de ForeverDB).
-- Usage : lua5.1 tools/test_sessions.lua
local fails = 0
local function check(ok, msg) print((ok and "ok   " or "FAIL ") .. msg); if not ok then fails = fails + 1 end end

-- cadre factice : accepte toutes les méthodes
local function Stub()
  local o = { _scripts = {}, _shown = false }
  return setmetatable(o, { __index = function(t, k)
    if k == "SetScript" then return function(self, ev, fn) self._scripts[ev] = fn end end
    if k == "IsShown" then return function(self) return self._shown end end
    if k == "Show" then return function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "CreateTexture" or k == "CreateFontString" then return function() return Stub() end end
    if k == "SetText" then return function(self, s) rawset(self, "_text", s) end end
    return function() end
  end })
end
_G.CreateFrame = function() return Stub() end
_G.UIParent = Stub()
_G.SlashCmdList = {}
_G.GetLocale = function() return "frFR" end
_G.print = print
_G.date = os.date

-- horloge et monde simulés
local T, gt = 1000000, 0
_G.time = function() return T end
_G.GetTime = function() return gt end
local zone = 1412
_G.Enum = { UIMapType = { Zone = 3 } }
_G.C_Map = {
  GetBestMapForUnit = function() return zone end,
  GetMapInfo = function(id) return { mapType = 3, name = "Zone " .. id } end,
}
_G.UnitName = function() return "Moi" end
_G.GetRealmName = function() return "Royaume" end
_G.UnitLevel = function() return 30 end
_G.UnitFactionGroup = function() return "Horde" end
_G.UnitGUID = function() return nil end
local money = 0
_G.GetMoney = function() return money end
local lootGuid
_G.GetLootSourceInfo = function() return lootGuid end
local sell = { [2447] = 100, [2318] = 50 }
_G.C_Item = { GetItemInfo = function(id) return "item" .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, sell[id] end }
_G.LOOT_ITEM_SELF = "Vous recevez le butin : %s."
_G.LOOT_ITEM_SELF_MULTIPLE = "Vous recevez le butin : %sx%d."
_G.C_Spell = { GetSpellName = function(id) return "sort" .. id end }

-- valeur « secrète » simulée (donjon) : une chaîne que le jeu interdit d'indexer (guid:match lève une erreur)
local SECRET = "Creature-0-1-2-3-99999-0000"
local smt = getmetatable("")
smt.__index = function(str, k)
  if str == SECRET then error("attempt to index a secret string value") end
  return string[k]
end
_G.issecretvalue = function(v) return v == SECRET end

local ns = {}
for _, f in ipairs({ "Locale", "Core", "Player", "Prices", "Sessions", "History" }) do
  assert(loadfile("naefarmfinder/" .. f .. ".lua"))("naefarmfinder", ns)
end
NaesFarmFinderDB = { price = "vendor", ahCut = 0.05, sessions = {}, region = "eu", ruleset = "Normal" }
ns.History.Init()
ns.Sessions.Init()
local S, ev = ns.Sessions, ns.Sessions.OnEvent
local function link(id) return "|cffffffff|Hitem:" .. id .. "::::|h[objet]|h|r" end

-- une cueillette : sort de récolte, butin, 2 objets
local function herb()
  ev("UNIT_SPELLCAST_SENT", "player", "Pacifique", "cast", 2366)
  gt = gt + 2
  lootGuid = "GameObject-0-1-2-3-1618-0001"
  ev("LOOT_OPENED")
  ev("CHAT_MSG_LOOT", "Vous recevez le butin : " .. link(2447) .. "x2.")
  ev("LOOT_CLOSED")
end
-- un mob tué (or), puis dépecé
local function killAndSkin()
  lootGuid = "Creature-0-1-2-3-2956-0002"
  ev("LOOT_OPENED")
  money = money + 250
  ev("PLAYER_MONEY")
  ev("LOOT_CLOSED")
  gt = gt + 5
  ev("UNIT_SPELLCAST_SENT", "player", "Tigre", "cast", 8613)
  gt = gt + 2
  ev("LOOT_OPENED")
  ev("CHAT_MSG_LOOT", "Vous recevez le butin : " .. link(2318) .. ".")
  ev("LOOT_CLOSED")
end

-- 1) une session normale : 6 cueillettes et un mob en 6 minutes, puis changement de zone
for i = 1, 6 do herb(); T = T + 60; gt = gt + 60 end
killAndSkin()
local cur = S.Current()
check(cur and cur.loots == 8, "session en cours : 8 butins (" .. tostring(cur and cur.loots) .. ")")
check(cur.kinds.herb == 6 and cur.kinds.kill == 1 and cur.kinds.skin == 1, "types : 6 cueillettes, 1 kill, 1 dépeçage")
check(cur.items[2447] == 12 and cur.items[2318] == 1 and cur.money == 250, "objets et or comptés")
-- un coffre (objet sans sort de récolte) ne compte pas
lootGuid = "GameObject-0-1-2-3-9999-0003"
ev("LOOT_OPENED"); ev("CHAT_MSG_LOOT", "Vous recevez le butin : " .. link(5000) .. "."); ev("LOOT_CLOSED")
check(S.Current().loots == 8 and not S.Current().items[5000], "coffre ignoré")
-- passage bref dans la zone voisine (frontière, grotte) : la session continue, le butin y compte
local db = NaesFarmFinderDB
T = T + 20
zone = 1413
ev("ZONE_CHANGED_NEW_AREA")
check(db.currentSession and #db.sessions == 0, "zone voisine depuis 20 s : session pas coupée")
herb(); T = T + 20; gt = gt + 20
check(db.currentSession and db.currentSession.loots == 9, "butin pris juste de l'autre côté de la frontière : compté")
zone = 1412
ev("ZONE_CHANGED_NEW_AREA")
check(db.currentSession and not db.currentSession.away, "retour dans la zone : la session continue")
local last = S.Current().last
T = T + 120 -- on traverse pendant 2 minutes, puis on change de zone
zone = 1413
ev("ZONE_CHANGED_NEW_AREA")
check(#db.sessions == 0 and db.currentSession, "zone quittée à l'instant : pas encore coupée")
T = T + 121
S.Current() -- rappel du minuteur
check(#db.sessions == 1 and not db.currentSession, "session enregistrée après 2 min hors de la zone")
local s = db.sessions[1]
check(s.stop == last, "fin de session = dernier butin, pas le changement de zone")
check(s.mainKind == "herb" and s.mainName == "Pacifique", "activité principale : herboristerie, Pacifique")
local value = 14 * 100 + 1 * 50 + 250
check(s.value == value, string.format("valeur à l'époque %d (attendu %d)", s.value, value))
check(math.abs(s.rate - value / (s.stop - s.start) * 3600) < 0.01, "or/h à l'époque")

-- 2) les prix changent : même butin aux prix actuels
sell[2447] = 200
ns.Prices.Reset()
local rows = ns.History.SessionRows()
check(rows[1].now > rows[1]["then"], string.format("or/h actuel %.0f > à l'époque %.0f", rows[1].now, rows[1]["then"]))
check(math.abs(ns.History.SessionRows()[1].diff - (14 * 100) / value) < 0.001, "écart = hausse de l'herbe seulement")

-- 3) trop court : un seul butin puis départ
herb()
T = T + 30
zone = 1412
ev("ZONE_CHANGED_NEW_AREA")
T = T + 121
S.Current()
check(#db.sessions == 1 and not db.currentSession, "session trop courte non enregistrée")

-- 4) une pause de plus de 15 min coupe la session
for i = 1, 6 do herb(); T = T + 60; gt = gt + 60 end
T = T + 1000
herb()
check(#db.sessions == 2 and db.currentSession and db.currentSession.loots == 1, "pause > 15 min : session terminée, une nouvelle commence")

-- 4 bis) donjon : GUID, noms et messages secrets ne doivent rien casser
lootGuid = SECRET
local okSecret, errSecret = pcall(function()
  ev("UNIT_SPELLCAST_SENT", SECRET, SECRET, SECRET, SECRET)
  ev("LOOT_OPENED"); ev("CHAT_MSG_LOOT", SECRET); ev("LOOT_CLOSED")
end)
lootGuid = nil
check(okSecret, "valeurs secrètes (donjon) : aucune erreur" .. (errSecret and (" : " .. tostring(errSecret)) or ""))

-- 5) classement et fenêtre
local rank = ns.History.RankingRows()
check(#rank == 1 and rank[1].count == 2, "classement : un farm (même zone, même herbe), deux sessions")
ns.History.Show()
ns.History.Update()
check(true, "fenêtre affichée sans erreur")

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
