-- Tests de la page de réglages et du bouton de la minicarte, avec l'API du jeu simulée.
-- Usage : lua5.1 tools/test_options.lua
local fails = 0
local function check(ok, msg) print((ok and "ok   " or "FAIL ") .. msg); if not ok then fails = fails + 1 end end

-- objets graphiques factices : gardent scripts, points, état coché, valeur, texte
local function Stub(kind, name)
  local o = { _scripts = {}, _kind = kind, _name = name, _shown = true }
  return setmetatable(o, { __index = function(t, k)
    if k == "SetScript" then return function(self, ev, fn) self._scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self._scripts[ev] end end
    if k == "SetPoint" then return function(self, a, rel, b, x, y) self._point = { a, rel, b, x, y } end end
    if k == "Show" then return function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "IsShown" then return function(self) return self._shown end end
    if k == "SetChecked" then return function(self, v) self._checked = v and true or false end end
    if k == "GetChecked" then return function(self) return self._checked end end
    if k == "SetValue" then return function(self, v)
      self._value = v
      if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
    end end
    if k == "GetValue" then return function(self) return self._value end end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "GetText" then return function(self) return self._text end end
    if k == "SetupMenu" then return function(self, gen) self._gen = gen end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return Stub(k) end end
    if k:match("^[%l_]") then return nil end -- un champ absent (pas une méthode) vaut nil, comme en jeu
    return function() end
  end })
end
local frames = {}
_G.CreateFrame = function(kind, name, parent, template)
  local f = Stub(kind, name); f._template = template; frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
_G.UIParent = Stub("Frame")
_G.Minimap = Stub("Frame")
Minimap.GetWidth = function() return 140 end
Minimap.GetHeight = function() return 140 end
Minimap.GetCenter = function() return 1000, 600 end
Minimap.GetEffectiveScale = function() return 1 end
local cursor = { 1000, 700 }
_G.GetCursorPosition = function() return cursor[1], cursor[2] end
local shape = "ROUND"
_G.GetMinimapShape = function() return shape end
_G.GameTooltip = { SetOwner = function() end, AddLine = function() end, Show = function() end, Hide = function() end }
local timers = {}
_G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function flush() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end

-- addon simulé autour d'Options.lua
local settings = {
  show = true, minimap = true, forMe = true, mobSkin = false, price = "auto", tsmSource = "DBMarket",
  mount = 60, minLoop = 6, detour = 1.25, gatherTime = 5, killTime = 25, occupancy = 0.5, stack = 1.5,
  minimapButton = { angle = 225 },
}
local calls = { invalidate = 0, refresh = 0, minimap = 0, history = 0 }
local ns = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Settings = function() return settings end,
  DEFAULTS = { mount = 60, minLoop = 6, detour = 1.25, gatherTime = 5, killTime = 25, occupancy = 0.5, stack = 1.5,
    mobSkin = false, price = "auto", tsmSource = "DBMarket", forMe = true, minimap = true, show = true },
  Planner = { Invalidate = function() calls.invalidate = calls.invalidate + 1 end },
  MapUI = { Refresh = function() calls.refresh = calls.refresh + 1 end },
  MiniMap = { Request = function() calls.minimap = calls.minimap + 1 end },
  History = { Show = function() calls.history = calls.history + 1 end, Toggle = function() calls.history = calls.history + 1 end },
}
local function Load(setup)
  frames, timers = {}, {}
  _G.Settings, _G.InterfaceOptions_AddCategory, _G.InterfaceOptionsFrame_OpenToCategory, _G.MenuUtil = nil, nil, nil, nil
  _G.FarmRouteFinderOptions, _G.FarmRouteFinderMinimapButton = nil, nil
  setup()
  assert(loadfile("FarmRouteFinder/Options.lua"))("FarmRouteFinder", ns)
  ns.Options.Init()
  return ns.Options
end
local function Find(pred) for _, f in ipairs(frames) do if pred(f) then return f end end end

-- 1) options du jeu récentes (Settings)
local registered, opened
local O = Load(function()
  _G.MenuUtil = {}
  _G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) registered = { frame = frame, name = name, GetID = function() return 42 end }; return registered end,
    RegisterAddOnCategory = function(c) c.added = true end,
    OpenToCategory = function(id) opened = id end,
  }
end)
check(registered and registered.added and registered.name == "Farm Route Finder", "page inscrite dans Options > AddOns")
O.Open()
check(opened == 42, "Open() ouvre la page dans les options du jeu")

local panel = _G.FarmRouteFinderOptions
panel:Show() -- OnShow : les contrôles reprennent les réglages
local sliders, checks = {}, {}
for _, f in ipairs(frames) do
  if f._kind == "Slider" then sliders[#sliders + 1] = f end
  if f._kind == "CheckButton" then checks[#checks + 1] = f end
end
check(#sliders == 7, "7 curseurs (" .. #sliders .. ")")
check(#checks == 5, "5 cases à cocher (" .. #checks .. ")")
check(sliders[1]:GetValue() == 60, "le curseur monture affiche le réglage (60)")
check(calls.invalidate == 0, "l'ouverture ne relance aucun calcul")

-- un curseur glissé : plusieurs valeurs, un seul recalcul
sliders[2]:SetValue(7.2); sliders[2]:SetValue(8); sliders[2]:SetValue(9.04)
check(settings.minLoop == 9, "durée de boucle arrondie au pas (9)")
check(calls.invalidate == 0, "pas de recalcul pendant le glissement")
flush()
check(calls.invalidate == 1, "un seul recalcul après la rafale")

-- cases : affichage sans recalcul, filtre avec recalcul
checks[1]:SetChecked(false); checks[1]._scripts.OnClick(checks[1])
check(settings.show == false and calls.invalidate == 1, "« afficher » : pas de recalcul")
checks[4]:SetChecked(false); checks[4]._scripts.OnClick(checks[4]); flush()
check(settings.forMe == false and calls.invalidate == 2, "« pour moi » : recalcul")
checks[3]:SetChecked(false); checks[3]._scripts.OnClick(checks[3])
local btn = _G.FarmRouteFinderMinimapButton
check(settings.minimapButton.hide == true and not btn._shown, "case du bouton : le bouton se cache")
checks[3]:SetChecked(true); checks[3]._scripts.OnClick(checks[3])
check(btn._shown, "case du bouton : il revient")

-- source de prix (menu moderne)
local dd = Find(function(f) return rawget(f, "_gen") end)
local radios = {}
dd._gen(dd, { CreateRadio = function(_, t, isSel, set, data) radios[#radios + 1] = { t = t, set = set, data = data } end })
check(#radios == 7 and radios[1].t == "OPT_SRC_auto", "7 sources de prix dans la liste")
radios[3].set(radios[3].data); flush()
check(settings.price == "fp" and calls.invalidate == 3, "choisir Forever Profiteer recalcule")

-- source TSM
local eb = Find(function(f) return f._kind == "EditBox" end)
eb:SetText("DBRegionMarketAvg"); eb._scripts.OnEnterPressed(eb); flush()
check(settings.tsmSource == "DBRegionMarketAvg", "source TSM enregistrée")

-- réinitialisation
local reset = Find(function(f) return rawget(f, "_text") == "OPT_RESET" end)
reset._scripts.OnClick(reset); flush()
check(settings.minLoop == 6 and settings.price == "auto" and settings.forMe == true and settings.show == true,
  "réglages par défaut restaurés")
check(sliders[2]:GetValue() == 6, "les curseurs suivent la réinitialisation")

-- 2) bouton de la minicarte
local function pos() return btn._point[4], btn._point[5] end
local x, y = pos()
check(x < 0 and y < 0 and math.abs(x - y) < 1e-6 and math.abs(math.sqrt(x * x + y * y) - 76) < 1e-6,
  "position par défaut : en bas à gauche, sur le bord")
btn._scripts.OnDragStart(btn)
cursor = { 1000, 700 } -- au-dessus du centre
btn._scripts.OnUpdate(btn)
x, y = pos()
check(math.abs(settings.minimapButton.angle - 90) < 1e-6 and math.abs(x) < 1e-6 and math.abs(y - 76) < 1e-6,
  "glissé vers le haut : bouton en haut, angle 90")
btn._scripts.OnDragStop(btn)
check(rawget(btn._scripts, "OnUpdate") == nil, "fin du glissement")
shape = "SQUARE"; settings.minimapButton.angle = 45; O.UpdateButton()
x, y = pos()
check(math.abs(x - 76) < 1e-6 and math.abs(y - 76) < 1e-6, "minicarte carrée : bouton dans le coin")
btn._scripts.OnClick(btn, "RightButton")
check(calls.history == 1, "clic droit : historique")
opened = nil; btn._scripts.OnClick(btn, "LeftButton")
check(opened == 42, "clic gauche : réglages")
shape = "ROUND"

-- 3) ancien système d'options
local legacy, openedLegacy = nil, 0
O = Load(function()
  _G.InterfaceOptions_AddCategory = function(p) legacy = p end
  _G.InterfaceOptionsFrame_OpenToCategory = function(p) if p == legacy then openedLegacy = openedLegacy + 1 end end
end)
check(legacy == _G.FarmRouteFinderOptions, "ancien système : page inscrite")
O.Open()
check(openedLegacy >= 1, "ancien système : page ouverte")
_G.FarmRouteFinderOptions:Show()
local cycler = Find(function(f) return rawget(f, "_template") == "UIPanelButtonTemplate" and rawget(f, "_text") == "OPT_SRC_auto" end)
check(cycler ~= nil, "sans menus modernes : bouton qui fait défiler les sources")
if cycler then cycler._scripts.OnClick(cycler); flush() end
check(settings.price == "tsm", "le bouton passe à la source suivante")

-- 4) aucun système d'options : fenêtre à part
O = Load(function() end)
local p = _G.FarmRouteFinderOptions
p:Hide()
O.Open()
check(p._shown and rawget(p, "standalone"), "sans options du jeu : fenêtre à part ouverte")
O.Open()
check(not p._shown, "deuxième appel : fenêtre fermée")

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
