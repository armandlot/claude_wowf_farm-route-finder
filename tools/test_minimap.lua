-- Tests du tracé sur la minicarte (découpe au bord, rotation, zoom) avec l'API du jeu simulée.
-- Usage : lua5.1 tools/test_minimap.lua
local fails = 0
local function check(ok, msg) print((ok and "ok   " or "FAIL ") .. msg); if not ok then fails = fails + 1 end end

-- objets graphiques factices : on garde les positions
LINES, DOTS = {}, {}
local function Region(kind)
  local o = { _shown = true }
  return setmetatable(o, { __index = function(t, k)
    if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
    if k == "Show" then return function(self) self._shown = true end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "SetStartPoint" then return function(self, _, _, x, y) self.a = { x, y } end end
    if k == "SetEndPoint" then return function(self, _, _, x, y) self.b = { x, y } end end
    if k == "SetPoint" then return function(self, _, _, _, x, y) self.p = { x, y } end end
    if k == "SetScript" then return function(self, ev, fn) self[ev] = fn end end
    if k == "CreateLine" then return function() local l = Region("line"); LINES[#LINES + 1] = l; return l end end
    if k == "CreateTexture" then return function() local d = Region("dot"); DOTS[#DOTS + 1] = d; return d end end
    if k == "GetFrameLevel" then return function() return 1 end end
    return function() end
  end })
end
FRAMES = {}
_G.CreateFrame = function() local f = Region("frame"); FRAMES[#FRAMES + 1] = f; return f end
_G.Minimap = Region("minimap")
Minimap.GetWidth = function() return 140 end
local zoom = 0
Minimap.GetZoom = function() return zoom end
_G.IsIndoors = function() return false end
local rotate, facing = "0", 0
_G.GetCVar = function() return rotate end
_G.GetPlayerFacing = function() return facing end
_G.Enum = { UIMapType = { Zone = 3 } }
local px, py = 0.5, 0.5
_G.C_Map = {
  GetBestMapForUnit = function() return 1412 end,
  GetMapInfo = function() return { mapType = 3 } end,
  GetPlayerMapPosition = function() return { GetXY = function() return px, py end } end,
}

local ns = { MapUI = { COLORS = { { 1, 1, 0 } } } }
local settings = { show = true, minimap = true, routes = { [1412] = { "herb:Test" } } }
ns.Settings = function() return settings end
ns.DB = function() return {} end
ns.Clean = function(v) return v end
-- une boucle carrée de 100 yards de côté, centrée 30 yards au nord du joueur, dans une zone de 1000 x 1000
local result = {
  mapW = 1000, mapH = 1000,
  points = { { x = 450, y = 420 }, { x = 550, y = 420 }, { x = 550, y = 520 }, { x = 450, y = 520 } },
  all = { { x = 0.5, y = 0.47 }, { x = 0.9, y = 0.9 } },
}
ns.Planner = { Result = function() return result end, Request = function() end }
for _, f in ipairs({ "Player", "MiniMap" }) do assert(loadfile("naefarmfinder/" .. f .. ".lua"))("naefarmfinder", ns) end
local MM = ns.MiniMap

-- 1) découpe
local x1, y1, x2, y2 = MM.Clip(0, 0, 200, 0, 70)
check(x1 == 0 and math.abs(x2 - 70) < 1e-9, "segment qui sort du cercle : coupé au bord")
check(MM.Clip(100, 100, 200, 100, 70) == nil, "segment hors du cercle : rien")
x1, y1, x2, y2 = MM.Clip(-200, 0, 200, 0, 70, true)
check(math.abs(x1 + 70) < 1e-9 and math.abs(x2 - 70) < 1e-9, "minicarte carrée : coupé aux deux bords")
check(MM.Clip(-200, 80, 200, 80, 70, true) == nil, "minicarte carrée : segment au-dessus, rien")

-- 2) tracé, minicarte fixe (nord en haut) : zoom 0 = 466 yards de diamètre -> 70 px pour 233 yards
MM.Init()
MM.Draw()
local shown = 0
for _, l in ipairs(LINES) do if l._shown and not l._ring then shown = shown + 1 end end
check(shown == 4, "4 traits pour une boucle de 4 arrêts (" .. shown .. ")")
local k = 70 / (466 + 2 / 3) * 2
local top -- l'arrêt (450, 420) : 50 yards à l'ouest, 80 au nord
for _, d in ipairs(LINES) do
  if d._shown and d._ring and math.abs(d._c[1] + 50 * k) < 1e-6 and math.abs(d._c[2] - 80 * k) < 1e-6 then top = d end
end
check(top ~= nil, "nord en haut : arrêt au nord-ouest placé en haut à gauche")

-- 3) minicarte qui tourne, joueur tourné vers l'ouest (facing = pi/2) : l'ouest est en haut
rotate, facing = "1", math.pi / 2
MM.Draw()
local found = false
for _, d in ipairs(LINES) do
  -- (450, 420) : 50 yards à l'ouest -> devant (haut), 80 au nord -> à droite
  if d._shown and d._ring and math.abs(d._c[2] - 50 * k) < 1e-6 and math.abs(d._c[1] - 80 * k) < 1e-6 then found = true end
end
check(found, "rotation : ce qui est devant le joueur est en haut")

-- 4) zoom maximal : la boucle dépasse, les traits sont coupés au bord
rotate, facing, zoom = "0", 0, 5
MM.Draw()
local inside = true
for _, l in ipairs(LINES) do
  if l._shown then
    for _, p in ipairs({ l.a, l.b }) do if p[1] * p[1] + p[2] * p[2] > 70 * 70 + 1e-6 then inside = false end end
  end
end
check(inside, "zoom 5 : tous les traits restent dans la minicarte")

-- 5) désactivée
settings.minimap = false
MM.Draw()
local any = false
for _, l in ipairs(LINES) do if l._shown then any = true end end
check(not any, "option désactivée : rien sur la minicarte")

-- 6) les arrêts sont des cercles creux : rien n'est dessiné au centre (l'icône du nœud reste visible)
settings.minimap = true
zoom = 0
MM.Draw()
local rings, hollow = 0, true
for _, l in ipairs(LINES) do
  if l._shown and l._ring then
    rings = rings + 1
    for _, p in ipairs({ l.a, l.b }) do
      local dx, dy = p[1] - l._c[1], p[2] - l._c[2]
      if dx * dx + dy * dy < 5.9 * 5.9 then hollow = false end
    end
  end
end
check(rings > 0 and hollow, "arrêts et spawns : cercles creux d'au moins 6 px de rayon")
check(#DOTS == 0, "plus aucun point plein sur la minicarte")
local clear = true
for _, l in ipairs(LINES) do
  if l._shown and not l._ring then
    for _, d in ipairs(LINES) do
      if d._shown and d._ring then
        for _, p in ipairs({ l.a, l.b }) do
          local dx, dy = p[1] - d._c[1], p[2] - d._c[2]
          if dx * dx + dy * dy < 7.9 * 7.9 then clear = false end
        end
      end
    end
  end
end
check(clear, "la boucle s'arrête au bord des cercles (le centre reste libre)")

-- 7) minicarte immobile : pas de nouveau tracé ; le joueur bouge : nouveau tracé
local overlay
for _, f in ipairs(FRAMES) do if rawget(f, "OnUpdate") then overlay = f end end
local draws, realDraw = 0, MM.Draw
MM.Draw = function() draws = draws + 1; realDraw() end
overlay.OnUpdate(overlay, 0.06); overlay.OnUpdate(overlay, 0.06)
draws = 0
for _ = 1, 10 do overlay.OnUpdate(overlay, 0.06) end
check(draws == 0, "joueur immobile : aucun nouveau tracé (" .. draws .. ")")
px = px + 0.001
overlay.OnUpdate(overlay, 0.06)
check(draws == 1, "le joueur bouge : un nouveau tracé")
draws = 0
for _ = 1, 20 do overlay.OnUpdate(overlay, 0.06) end
check(draws == 1, "immobile : un tracé de sécurité par seconde (" .. draws .. ")")
MM.Dirty(); overlay.OnUpdate(overlay, 0.06)
check(draws == 2, "réglage changé : nouveau tracé")
MM.Draw = realDraw

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
