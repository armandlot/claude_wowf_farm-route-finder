-- Test de fumée : charge tout l'addon avec une API WoW simulée et les vraies données ForeverDB,
-- active une route sur une carte, fait tourner le calcul en tâche de fond et le dessin.
-- Usage : lua5.1 tools/smoke_ingame.lua <dossier forever-db> [uiMap] [nombre de farms à activer]
local dir, uiMap, howMany = arg[1], tonumber(arg[2] or "1412"), tonumber(arg[3] or "3")

-- objet "frame" factice : accepte n'importe quelle méthode, garde les scripts
local function Stub(name)
  local o = { _scripts = {}, _name = name, _w = 1000, _h = 667, _shown = true, _text = false, _gen = false }
  return setmetatable(o, { __index = function(t, k)
    if k == "SetScript" then return function(self, ev, fn) self._scripts[ev] = fn end end
    if k == "HookScript" then return function(self, ev, fn) self._scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self._scripts[ev] end end
    if k == "GetWidth" then return function(self) return self._w end end
    if k == "GetHeight" then return function(self) return self._h end end
    if k == "IsShown" then return function(self) return self._shown end end
    if k == "Show" then return function(self) self._shown = true end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "GetEffectiveScale" then return function() return 1 end end
    if k == "CreateLine" then return function() LINES = (LINES or 0) + 1; return Stub(k) end end
    if k == "CreateTexture" or k == "CreateFontString" then
      return function(self) local s = Stub(k); rawset(s, "_parent", self); return s end
    end
    if k == "SetText" then return function(self, txt) self._text = txt end end
    if k == "SetupMenu" then return function(self, gen) self._gen = gen end end
    return function() end
  end })
end

local frames = {}
DOTS = {}
_G.CreateFrame = function(kind, name, parent, template)
  local f = Stub(kind); frames[#frames + 1] = f
  if kind == "Frame" and parent and rawget(parent, "_name") == "Frame" then DOTS[#DOTS + 1] = f end
  return f
end
_G.MenuUtil = {}
_G.Enum = { UIMapType = { Zone = 3 } }
_G.C_Map = {
  GetMapInfo = function(id)
    if id == 1414 or id == 1415 then return { mapType = 2, name = "Continent " .. id } end
    return { mapType = 3, name = "Carte " .. id, parentMapID = 1414 }
  end,
  GetBestMapForUnit = function() return uiMap end,
}
_G.C_AddOns = { LoadAddOn = function(n)
  if n == "ForeverDB" then
    local D = dofile("tools/fdb_load.lua")(dir); _G.ForeverDB = D; return true
  end
  if n == "ForeverDB_Locales" then
    -- seuls les textes de la langue du client sont gardés, comme en jeu
    local env = { GetLocale = _G.GetLocale, setmetatable = setmetatable }
    local folder = dir .. "/ForeverDB_Locales"
    for line in io.lines(folder .. "/ForeverDB_Locales.toc") do
      local f = line:match("^([%w_]+%.lua)%s*$")
      if f then local c = assert(loadfile(folder .. "/" .. f)); setfenv(c, env); c() end
    end
    _G.ForeverDBLocale = env.ForeverDBLocale
    return true
  end
  return false, "MISSING"
end }
-- objets : inconnus au premier appel, puis "chargés" (comme le client WoW), prix marchand tiré de ForeverDB
local requested = {}
_G.C_Item = {
  GetItemInfo = function(id)
    if not requested[id] then return nil end
    local p = ForeverDB.iprice and ForeverDB.iprice[id]
    return "item" .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, (p and p[2] or 0) * 4
  end,
  RequestLoadItemDataByID = function(id) requested[id] = true end,
  GetItemNameByID = function(id) return "item" .. id end,
}
_G.GetTime = function() return os.clock() end
_G.time, _G.date = os.time, os.date
-- personnage : LEVEL=30 PROFS="Herboristerie:150,Dépeçage:130" (par défaut niveau 60, trois métiers à 300)
_G.UnitLevel = function() return tonumber(os.getenv("LEVEL") or "60") end
local profs = {}
for name, rank in (os.getenv("PROFS") or "Herbalism:300,Mining:300,Skinning:300"):gmatch("([^:,]+):(%d+)") do
  profs[#profs + 1] = { name, tonumber(rank) }
end
_G.GetNumSkillLines = function() return #profs end
_G.GetSkillLineInfo = function(i) return profs[i][1], false, true, profs[i][2] end
_G.C_Timer = { After = function(_, fn) fn() end }
-- Auctionator simulé (AUCTIONATOR=1) : prix = 3 x marchand, âge 2 jours, rappel de mise à jour gardé
local auctionatorCb
if os.getenv("AUCTIONATOR") == "1" then
  _G.Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(_, id) local p = ForeverDB.iprice and ForeverDB.iprice[id]; return p and p[2] and p[2] * 3 or nil end,
    GetAuctionAgeByItemID = function() return 2 end,
    RegisterForDBUpdate = function(_, cb) auctionatorCb = cb end,
  } } }
  print("Auctionator simulé")
end
_G.UnitFactionGroup = function() return "Horde" end
_G.GetLocale = function() return os.getenv("LOCALE") or "frFR" end
-- info-bulle : on garde les lignes ajoutées
TIP = {}
_G.GameTooltip = {
  SetOwner = function() TIP = {} end,
  AddLine = function(_, t) TIP[#TIP + 1] = t end,
  AddDoubleLine = function(_, a, b) TIP[#TIP + 1] = a .. "  " .. b end,
  Show = function() end, Hide = function() end,
}
_G.ITEM_QUALITY_COLORS = {}
_G.GetCoinTextureString = function(c) return string.format("%dpo%02dpa%02dpc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100) end
local clock = 0
_G.debugprofilestop = function() return os.clock() * 1000 end
_G.hooksecurefunc = function(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end
_G.SlashCmdList = {}
local mapId = uiMap
_G.WorldMapFrame = Stub("WorldMapFrame")
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(self, id) mapId = id; print("carte affichée : " .. id) end
WorldMapFrame.OnMapChanged = function() end
WorldMapFrame.ScrollContainer = Stub("ScrollContainer")
WorldMapFrame.ScrollContainer.Child = Stub("Canvas")
WorldMapFrame.ScrollContainer.GetCanvasScale = function() return 1 end

_G.UIParent = Stub("UIParent")

-- OpenMap simulé (OPENMAP=1) : carte assemblée affichée, conversions identité
local omToggle
if os.getenv("OPENMAP") == "1" then
  _G.OpenMapAPI = {
    major = 1, version = 7,
    IsStitched = function() return true end,
    GetView = function() return 0.5, 0.5, 3 end,
    MapAt = function() return uiMap end,
    WorldFromMap = function(m, x, y) return x, y end,
    MapFromWorld = function(m, u, v) return u, v end,
    ArtTopLevel = function() return 500 end,
    RegisterMenuToggle = function(owner, t) omToggle = t end,
    RefreshMenuToggles = function() end,
    RegisterCallback = function() end,
  }
  print("OpenMap simulé")
end

-- chargement de l'addon dans l'ordre du .toc
local ns = {}
for line in io.lines("naefarmfinder/naefarmfinder.toc") do
  local f = line:match("^([%w_]+%.lua)%s*$")
  if f then assert(loadfile("naefarmfinder/" .. f))("naefarmfinder", ns) end
end
local events = frames[#frames]._scripts.OnEvent -- frame d'événements de Core.lua
for _, f in ipairs(frames) do if f._scripts.OnEvent then events = f._scripts.OnEvent end end
events(nil, "ADDON_LOADED", "naefarmfinder")
events(nil, "PLAYER_LOGIN")

-- ouverture de la liste : on exécute le générateur de menu avec une racine factice
local dropdown
for _, f in ipairs(frames) do if f._gen and not dropdown then dropdown = f end end -- la première : celle de la carte
assert(dropdown, "liste déroulante non créée")
local checkboxes, buttons, radios = {}, {}, {}
local QUIET = false
local function Root(prefix)
  return {
    CreateTitle = function(_, t) if not QUIET then print(prefix .. "[titre] " .. t) end end,
    CreateDivider = function() end,
    CreateButton = function(_, t, fn)
      if not QUIET then print(prefix .. "[menu] " .. t) end
      if fn then buttons[#buttons + 1] = { text = t, fn = fn } end
      return Root(prefix .. "   ")
    end,
    CreateRadio = function(_, t, isSel, setSel, data) radios[#radios + 1] = { text = t, set = setSel, data = data } end,
    CreateCheckbox = function(_, t, isSel, setSel, data)
      checkboxes[#checkboxes + 1] = { text = t, set = setSel, data = data }
    end,
    SetScrollMode = function() end,
  }
end
dropdown._gen(dropdown, Root(""))
print(#checkboxes - 1 .. " farms dans la liste")
for _, c in ipairs(checkboxes) do if c.text:find("ff5555") then print("   non faisable : " .. c.text); break end end

-- on active les premiers farms de chaque catégorie
local picked = {}
local forMe
for _, c in ipairs(checkboxes) do
  local kind = c.data and c.data:match("^(%a+):")
  if not kind then forMe = c; kind = "?" end
  picked[kind] = (picked[kind] or 0) + 1
  if c.data and picked[kind] == 1 and #(NaesFarmFinderDB.routes[uiMap] or {}) < howMany then
    print("activation : " .. c.data); c.set(c.data)
  end
end

-- le calcul tourne par tranches de 8 ms : on simule les images
local runner
for _, f in ipairs(frames) do if f._scripts.OnUpdate then runner = f end end
local frames_n = 0
while runner._shown and frames_n < 100000 do runner._scripts.OnUpdate(runner); frames_n = frames_n + 1 end
print(frames_n .. " images de calcul")
print("texte affiché sur la carte :")
for _, f in ipairs(frames) do end
local info = WorldMapFrame.ScrollContainer
-- le FontString est un enfant créé par CreateFontString : on relit le dernier texte via MapUI
ns.MapUI.Refresh()
print("lignes de route créées : " .. tostring(LINES))
assert((LINES or 0) > 0, "aucune ligne dessinée")
if omToggle then
  print("interrupteur OpenMap : " .. omToggle.label .. ", get=" .. tostring(omToggle.get()))
  omToggle.set(false); assert(NaesFarmFinderDB.show == false)
  omToggle.set(true); assert(NaesFarmFinderDB.show == true)
end
-- survol d'un arrêt de la boucle et d'un point de spawn
local stop, spawn
for _, d in ipairs(DOTS) do
  local t = rawget(d, "tip")
  if t and t.stop and not stop then stop = d end
  if t and not t.stop and not spawn then spawn = d end
end
assert(stop and spawn, "points sans info-bulle")
stop._scripts.OnEnter(stop)
print("info-bulle d'un arrêt :"); for _, l in ipairs(TIP) do print("   | " .. l) end
spawn._scripts.OnEnter(spawn)
print("info-bulle d'un spawn :"); for _, l in ipairs(TIP) do print("   | " .. l) end
ns.MapUI.PrintDetail()
SlashCmdList.FARMROUTEFINDER("boucle 8")
SlashCmdList.FARMROUTEFINDER("")
SlashCmdList.FARMROUTEFINDER("historique")
SlashCmdList.FARMROUTEFINDER("reglages")
SlashCmdList.FARMROUTEFINDER("bouton")
SlashCmdList.FARMROUTEFINDER("bouton")
SlashCmdList.FARMROUTEFINDER("")

-- choix de la zone
print(#radios .. " zones dans le sous-menu Zone ; " .. radios[1].text)
assert(#radios > 40, "liste des zones incomplète")
-- meilleures zones : info-bulle de la liste, calcul en tâche de fond, puis le sous-menu
ns.MapUI.ShowBest(dropdown)
print("info-bulle avant calcul :"); for _, l in ipairs(TIP) do print("   | " .. l) end
local t0 = os.clock()
frames_n = 0
local worst = 0
while runner._shown and frames_n < 1000000 do local t = os.clock(); runner._scripts.OnUpdate(runner); worst = math.max(worst, (os.clock() - t) * 1000); frames_n = frames_n + 1 end
print(string.format("image la plus longue : %.1f ms", worst))
print(string.format("classement : %d tranches de calcul, %.1f s", frames_n, os.clock() - t0))
local pf = ns.Planner.perf
print(string.format("plus longue étape de calcul : %.1f ms (%s), %d étapes de plus de 16 ms sur %d",
  pf.maxStep, pf.maxStepId, pf.slowSteps, pf.steps))
-- garde-fou : aucune étape ne doit figer le jeu (une image = 16 ms ; marge pour la machine de test)
assert(pf.maxStep < 30, "étape de calcul trop longue : " .. pf.maxStep .. " ms")
-- un point de compétence gagné ne relance pas le classement ; un nouveau farm débloqué, si
-- (test sur le dépeçage : ses seuils viennent du niveau des mobs)
local sk
for _, pr in ipairs(profs) do if pr[1] == "Skinning" or pr[1] == "Dépeçage" then sk = pr end end
if sk then
  local rank = sk[2]
  sk[2] = rank + 1
  ns.Planner.RequestRanking()
  assert(not ns.Planner.Busy(), "classement relancé pour un simple point de compétence")
  sk[2] = 1
  ns.Planner.RequestRanking()
  assert(ns.Planner.Busy(), "classement pas relancé alors que des farms ne sont plus accessibles")
  while runner._shown do runner._scripts.OnUpdate(runner) end
  sk[2] = rank
  ns.Planner.RequestRanking()
  while runner._shown do runner._scripts.OnUpdate(runner) end
end
print("classement : relancé seulement quand un farm devient accessible ou ne l'est plus")
ns.MapUI.ShowBest(dropdown)
print("info-bulle des meilleures zones :"); for _, l in ipairs(TIP) do print("   | " .. l) end
assert(#TIP > 8, "classement vide")
buttons = {}
QUIET = true
dropdown._gen(dropdown, Root(""))
QUIET = false
local best
for _, b in ipairs(buttons) do if b.text:match("^1%. ") then best = b; break end end
assert(best, "pas d'entrée dans « Meilleures zones »")
print("clic : " .. best.text)
best.fn()
while runner._shown do runner._scripts.OnUpdate(runner) end
ns.MapUI.Refresh()
print("routes actives de la carte " .. WorldMapFrame:GetMapID() .. " : " .. table.concat(NaesFarmFinderDB.routes[WorldMapFrame:GetMapID()], ", "))
if auctionatorCb then
  print("scan Auctionator simulé")
  local shownMap = WorldMapFrame:GetMapID()
  local shownKey = NaesFarmFinderDB.routes[shownMap][1]
  auctionatorCb()
  assert(NaesFarmFinderDB.auctionatorSync, "date du scan non notée")
  assert(ns.Planner.Result(shownMap, shownKey), "route effacée pendant le recalcul des prix")
  assert(ns.Planner.Busy(), "route pas recalculée après le scan")
  while runner._shown do runner._scripts.OnUpdate(runner) end
  ns.MapUI.ShowBest(dropdown)
  print("info-bulle après le scan :"); for i, l in ipairs(TIP) do if i > #TIP - 5 then print("   | " .. l) end end
  local list = ns.Planner.Ranking()
  assert(list, "classement non recalculé après le scan")
end
print("OK : aucune erreur Lua")
