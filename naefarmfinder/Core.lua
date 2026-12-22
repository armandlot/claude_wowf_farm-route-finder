-- Nae's Farm Finder : initialisation, réglages sauvegardés, commandes /frf.
local ADDON, ns = ...
ns.name = ADDON

local DEFAULTS = {
  mount = 60,          -- bonus de vitesse de la monture en % (0 = à pied, 60, 100)
  detour = 1.25,       -- facteur appliqué à la ligne droite (relief, contournements)
  minLoop = 6,         -- durée minimale d'une boucle, en minutes (<= 10 changements de couche par heure)
  gatherTime = 5,      -- secondes par nœud récolté (incantation + butin + ralentissement)
  killTime = 25,       -- secondes par mob (combat + butin + dépeçage)
  nodeRespawn = 300,   -- réapparition d'un nœud (s), faute de mieux
  mobRespawn = 300,    -- réapparition d'un mob (s) quand ForeverDB n'a pas de relevé
  occupancy = 0.5,     -- part des points de spawn d'herbe/minerai réellement occupés à un instant donné
  stack = 1.5,         -- quantité moyenne de l'objet principal par récolte
  mobSkin = false,     -- farm de mobs : compter aussi le dépeçage
  price = "auto",      -- auto | tsm | fp | auctionator | fdb | vendor
  tsmSource = "DBMarket",
  ahCut = 0.05,        -- commission de l'hôtel des ventes
  ruleset = "Normal",  -- type de royaume pour les prix ForeverDB_Full (Normal = PvE)
  forMe = true,        -- filtre « pour moi » : métiers et niveau du personnage
  minimap = true,      -- afficher aussi la boucle de ta zone sur la minicarte
  minimapButton = { angle = 225, hide = false }, -- bouton de la minicarte (position, masqué)
  show = true,         -- afficher les routes (interrupteur d'OpenMap ou /frf afficher)
  routes = {},         -- [uiMap] = { farmKey, ... } routes affichées
  sessions = {},       -- sessions de farm terminées (historique)
}

ns.DEFAULTS = DEFAULTS

-- Valeurs « secrètes » (donjons, combat) : le jeu interdit de les lire, les comparer ou les indexer.
-- ns.Clean(v) rend nil pour une valeur secrète, la valeur sinon.
local issecret = issecretvalue
function ns.Clean(v)
  if v ~= nil and issecret and issecret(v) then return nil end
  return v
end

local function Merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then dst[k] = {}; Merge(dst[k], v) else dst[k] = v end
    end
  end
end

function ns.Print(...)
  print("|cffffcc33Nae's Farm Finder|r :", ...)
end

function ns.Money(c)
  if not c then return "?" end
  c = math.floor(c + 0.5)
  if c >= 10000 then c = c - c % 100 end -- au-delà d'1 po, on n'affiche pas les pièces de cuivre
  if GetCoinTextureString then return GetCoinTextureString(c) end
  return string.format("%d po %02d pa", math.floor(c / 10000), math.floor(c / 100) % 100)
end

-- charge ForeverDB à la demande (addon LoadOnDemand, ~60 Mo en mémoire)
function ns.DB()
  if ForeverDB then return ForeverDB end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  local ok, reason = load("ForeverDB")
  if not ok then
    ns.Print(string.format(ns.L.FDB_MISSING, tostring(reason)))
    return nil
  end
  local okLoc = load("ForeverDB_Locales")
  ns.hasLocales = okLoc and ForeverDBLocale ~= nil
  return ForeverDB
end

-- textes de ForeverDB_Locales pour la langue du client (enGB = anglais : pas de table)
local function Loc()
  return ns.hasLocales and ForeverDBLocale.loc and ForeverDBLocale.loc[ns.locale]
end

-- nom d'un farm (objet de récolte ou PNJ) dans la langue du joueur
function ns.LocalName(farm)
  local loc = Loc()
  if loc then
    local t = (farm.kind == "herb" or farm.kind == "ore") and loc.obj or loc.npc
    local n = t and t[farm.ids[1]]
    if n then return n end
  end
  return farm.name
end

-- nom d'un objet dans la langue du joueur : le client d'abord, puis ForeverDB_Locales, puis l'anglais
function ns.ItemName(item)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item)
  if n then return n end
  if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
  local loc = Loc()
  n = loc and loc.item and loc.item[item]
  if n then return n end
  local r = ForeverDB and ForeverDB.item and ForeverDB.item[item]
  return (r and r[1]) or string.format(ns.L.ITEM_N, item)
end

function ns.Settings() return NaesFarmFinderDB end

local function Help()
  local s, L = ns.Settings(), ns.L
  ns.Print(L.HELP_INTRO)
  print(string.format(L.HELP_MOUNT, s.mount))
  print(string.format(L.HELP_LOOP, s.minLoop))
  print(string.format(L.HELP_PRICE, s.price))
  print(string.format(L.HELP_TSM, s.tsmSource))
  print(string.format(L.HELP_TIMES, s.gatherTime, s.killTime))
  print(string.format(L.HELP_OCC, s.occupancy))
  print(string.format(L.HELP_SKIN, s.mobSkin and "on" or "off"))
  print(string.format(L.HELP_FILTER, s.forMe and "on" or "off"))
  print(L.HELP_HISTORY)
  print(L.HELP_MINIMAP)
  print(L.HELP_OPTIONS)
  print(L.HELP_SHOW)
  print(L.HELP_CLEAR)
  print(L.HELP_DETAIL)
  print(L.HELP_PERF)
end

-- les commandes s'écrivent en anglais ou en français, quelle que soit la langue du client
local NUM = { mount = "mount", monture = "mount", loop = "minLoop", boucle = "minLoop", gather = "gatherTime",
  recolte = "gatherTime", kill = "killTime", combat = "killTime", occupancy = "occupancy", occupation = "occupancy",
  stack = "stack", pile = "stack", detour = "detour" }
local ALIAS = { prix = "price", depecage = "skin", afficher = "show", effacer = "clear", filtre = "filter",
  historique = "history", minicarte = "minimap",
  reglages = "options", ["réglages"] = "options", config = "options", bouton = "button" }

SLASH_FARMROUTEFINDER1 = "/frf"
SLASH_FARMROUTEFINDER2 = "/nff"
SlashCmdList.FARMROUTEFINDER = function(msg)
  local s = ns.Settings()
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  cmd = ALIAS[cmd] or cmd
  local L = ns.L
  if NUM[cmd] and tonumber(rest) then
    s[NUM[cmd]] = tonumber(rest)
    ns.Print(string.format(L.SET, cmd, rest))
    ns.Planner.Invalidate()
  elseif cmd == "price" and rest ~= "" then
    s.price = rest:lower()
    ns.Prices.Reset(); ns.Planner.Invalidate()
    ns.Print(string.format(L.PRICE_SOURCE, s.price))
  elseif cmd == "tsm" and rest ~= "" then
    s.tsmSource = rest
    ns.Prices.Reset(); ns.Planner.Invalidate()
    ns.Print(string.format(L.TSM_SOURCE, rest))
  elseif cmd == "skin" then
    s.mobSkin = (rest == "on")
    ns.Planner.Invalidate()
    ns.Print(string.format(L.MOB_SKIN, s.mobSkin and L.YES or L.NO))
  elseif cmd == "filter" then
    if rest == "on" or rest == "off" then s.forMe = (rest == "on") else s.forMe = not s.forMe end
    ns.Planner.Invalidate()
    ns.Print(string.format(L.FOR_ME_STATE, s.forMe and L.YES or L.NO))
  elseif cmd == "show" then
    s.show = not s.show
    ns.Print(s.show and L.SHOWN or L.HIDDEN)
  elseif cmd == "clear" then
    ns.MapUI.ClearCurrent()
  elseif cmd == "options" then
    ns.Options.Open()
  elseif cmd == "button" then
    s.minimapButton.hide = not s.minimapButton.hide
    ns.Options.UpdateButton()
    ns.Print(string.format(L.BUTTON_STATE, s.minimapButton.hide and L.NO or L.YES))
  elseif cmd == "minimap" then
    s.minimap = not s.minimap
    ns.MiniMap.Request()
    ns.Print(string.format(L.MINIMAP_STATE, s.minimap and L.YES or L.NO))
  elseif cmd == "history" then
    ns.History.Toggle()
  elseif cmd == "detail" then
    ns.MapUI.PrintDetail()
  elseif cmd == "perf" then
    local p = ns.Planner.perf
    ns.Print(string.format(L.PERF_JOBS, p.maxStep, p.maxStepId, p.slowSteps, p.steps))
    print(string.format(L.PERF_ZONE, p.maxZone, p.maxZoneId, p.syncZones))
    local up = UpdateAddOnMemoryUsage or (C_AddOns and C_AddOns.UpdateAddOnMemoryUsage)
    local get = GetAddOnMemoryUsage or (C_AddOns and C_AddOns.GetAddOnMemoryUsage)
    if up and get then
      pcall(up)
      local ok1, me = pcall(get, ADDON)
      local ok2, db = pcall(get, "ForeverDB")
      print(string.format(L.PERF_MEM, (ok1 and me or 0) / 1024, (ok2 and db or 0) / 1024))
    end
    p.maxStep, p.maxStepId, p.slowSteps, p.steps, p.maxZone, p.maxZoneId, p.syncZones = 0, "", 0, 0, 0, "", 0
  elseif cmd == "fpinfo" then
    local list = ns.Prices.FPStamps()
    if #list == 0 then ns.Print(L.FPINFO_NONE) else ns.Print(L.FPINFO_HEAD) end
    for i = 1, math.min(#list, 15) do
      local e = list[i]
      print(string.format("  %s%s = %s", e.named and "|cff00ff00*|r " or "  ", e.path, date("%Y-%m-%d %H:%M", e.ts)))
    end
  else
    Help()
  end
  if ns.MapUI then ns.MapUI.Refresh() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    NaesFarmFinderDB = NaesFarmFinderDB or {}
    Merge(NaesFarmFinderDB, DEFAULTS)
    if NaesFarmFinderDB.price == "umbral" then NaesFarmFinderDB.price = "auto" end -- source retirée
  elseif event == "PLAYER_LOGIN" then
    ns.MapUI.Init()
    ns.History.Init()
    ns.MiniMap.Init()
    ns.Options.Init()
    ns.Sessions.Init()
    -- nouveaux prix Auctionator : routes et classement recalculés
    ns.Prices.HookAuctionator(function() ns.MapUI.PricesChanged() end)
    ns.Prices.HookFP(function() ns.MapUI.PricesChanged() end)
  end
end)
