-- Farm Route Finder : initialisation, réglages sauvegardés, commandes /frf.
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
  price = "auto",      -- auto | tsm | auctionator | umbral | fdb | vendor
  tsmSource = "DBMarket",
  ahCut = 0.05,        -- commission de l'hôtel des ventes
  ruleset = "Normal",  -- type de royaume pour les prix ForeverDB_Full / Umbral (Normal = PvE)
  region = "eu",
  show = true,         -- afficher les routes (interrupteur d'OpenMap ou /frf afficher)
  routes = {},         -- [uiMap] = { farmKey, ... } routes affichées
}

local function Merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then dst[k] = {}; Merge(dst[k], v) else dst[k] = v end
    end
  end
end

function ns.Print(...)
  print("|cffffcc33Farm Route Finder|r :", ...)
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
    ns.Print("ForeverDB est introuvable (" .. tostring(reason) .. "). Installe l'addon ForeverDB (CurseForge).")
    return nil
  end
  local okLoc = load("ForeverDB_Locales")
  ns.hasLocales = okLoc and ForeverDBLocale ~= nil
  return ForeverDB
end

-- nom traduit d'un objet / PNJ si ForeverDB_Locales est installé
function ns.LocalName(farm)
  local loc = ns.hasLocales and ForeverDBLocale.loc and ForeverDBLocale.loc[GetLocale()]
  if loc then
    local t = (farm.kind == "herb" or farm.kind == "ore") and loc.obj or loc.npc
    local n = t and t[farm.ids[1]]
    if n then return n end
  end
  return farm.name
end

function ns.Settings() return FarmRouteFinderDB end

local function Help()
  local s = ns.Settings()
  ns.Print("ouvre la carte d'une zone et utilise la liste « Farm » en haut à droite.")
  print(string.format("  /frf monture %d   - bonus de vitesse en %% (0, 60, 100)", s.mount))
  print(string.format("  /frf boucle %g    - durée minimale d'une boucle en minutes", s.minLoop))
  print(string.format("  /frf prix %s      - source : auto, tsm, auctionator, umbral, fdb, vendor", s.price))
  print(string.format("  /frf tsm %s  - source de prix TSM", s.tsmSource))
  print(string.format("  /frf recolte %d / combat %d - secondes par nœud / par mob", s.gatherTime, s.killTime))
  print(string.format("  /frf occupation %g - part des spawns d'herbe/minerai occupés", s.occupancy))
  print(string.format("  /frf depecage %s  - compter le dépeçage dans le farm de mobs", s.mobSkin and "on" or "off"))
  print("  /frf afficher     - affiche / masque les routes")
  print("  /frf effacer      - enlève les routes de la carte affichée")
  print("  /frf detail       - détail des gains de chaque route affichée")
end

local NUM = { monture = "mount", boucle = "minLoop", recolte = "gatherTime", combat = "killTime", occupation = "occupancy",
  pile = "stack", detour = "detour" }

SLASH_FARMROUTEFINDER1 = "/frf"
SlashCmdList.FARMROUTEFINDER = function(msg)
  local s = ns.Settings()
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if NUM[cmd] and tonumber(rest) then
    s[NUM[cmd]] = tonumber(rest)
    ns.Print(cmd .. " = " .. rest)
    ns.Planner.Invalidate()
  elseif cmd == "prix" and rest ~= "" then
    s.price = rest:lower()
    ns.Prices.Reset(); ns.Planner.Invalidate()
    ns.Print("source de prix : " .. s.price)
  elseif cmd == "tsm" and rest ~= "" then
    s.tsmSource = rest
    ns.Prices.Reset(); ns.Planner.Invalidate()
    ns.Print("source TSM : " .. rest)
  elseif cmd == "depecage" then
    s.mobSkin = (rest == "on")
    ns.Planner.Invalidate()
    ns.Print("dépeçage dans le farm de mobs : " .. (s.mobSkin and "oui" or "non"))
  elseif cmd == "afficher" then
    s.show = not s.show
    ns.Print("routes " .. (s.show and "affichées" or "masquées"))
  elseif cmd == "effacer" then
    ns.MapUI.ClearCurrent()
  elseif cmd == "detail" then
    ns.MapUI.PrintDetail()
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
    FarmRouteFinderDB = FarmRouteFinderDB or {}
    Merge(FarmRouteFinderDB, DEFAULTS)
  elseif event == "PLAYER_LOGIN" then
    ns.MapUI.Init()
  end
end)
