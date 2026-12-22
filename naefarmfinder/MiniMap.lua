-- Minicarte : la boucle de la zone où tu te trouves (trait, arrêts et spawns connus), autour de toi.
-- Affichage seulement : position du joueur, zoom et rotation de la minicarte, lus à chaque image.
local _, ns = ...
local MM = {}
ns.MiniMap = MM

-- diamètre de la minicarte en yards, selon le zoom (0 à 5), dehors et dedans (valeurs du jeu)
local SIZE = {
  outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
  indoor = { [0] = 300, 240, 180, 120, 80, 50 },
}
-- rayon (pixels) des cercles : assez large pour voir l'icône du nœud dedans
local STOP_R, SPAWN_R = 8, 6
local UPDATE = 0.05 -- secondes entre deux vérifications (le tracé n'est refait que si quelque chose a bougé)
local FORCE = 1     -- secondes : tracé refait de toute façon (réglages changés ailleurs)

local overlay
local linePool, ringPool = {}, {}
local usedLines, usedRings = 0, 0
local elapsed, sinceDraw = 0, 0

local function Line()
  usedLines = usedLines + 1
  local l = linePool[usedLines]
  if not l then
    l = overlay:CreateLine(nil, "OVERLAY")
    l:SetTexture("Interface\\Buttons\\WHITE8X8")
    linePool[usedLines] = l
  end
  l:Show()
  return l
end

-- cercle fin et creux (des segments, sans texture) : les icônes de nœuds de la minicarte restent visibles dedans
local function Ring(x, y, radius, segments, c, alpha, thick)
  local step = 2 * math.pi / segments
  for i = 0, segments - 1 do
    usedRings = usedRings + 1
    local l = ringPool[usedRings]
    if not l then
      l = overlay:CreateLine(nil, "OVERLAY")
      l:SetTexture("Interface\\Buttons\\WHITE8X8")
      l._ring = true
      ringPool[usedRings] = l
    end
    local a1, a2 = i * step, (i + 1) * step
    l:SetThickness(thick)
    l:SetColorTexture(c[1], c[2], c[3], alpha)
    l:SetStartPoint("CENTER", overlay, x + radius * math.cos(a1), y + radius * math.sin(a1))
    l:SetEndPoint("CENTER", overlay, x + radius * math.cos(a2), y + radius * math.sin(a2))
    l._c = { x, y }
    l:Show()
  end
end

local function Clear()
  for i = 1, usedLines do linePool[i]:Hide() end
  for i = 1, usedRings do ringPool[i]:Hide() end
  usedLines, usedRings = 0, 0
end

-- coupe le segment AB à la forme de la minicarte (cercle de rayon R, ou carré de demi-côté R) ;
-- renvoie le morceau visible, ou nil
function MM.Clip(ax, ay, bx, by, R, square)
  local dx, dy = bx - ax, by - ay
  local t0, t1 = 0, 1
  if square then
    -- Liang-Barsky sur le carré [-R, R]
    local p = { -dx, dx, -dy, dy }
    local q = { ax + R, R - ax, ay + R, R - ay }
    for i = 1, 4 do
      if p[i] == 0 then
        if q[i] < 0 then return nil end
      else
        local t = q[i] / p[i]
        if p[i] < 0 then t0 = math.max(t0, t) else t1 = math.min(t1, t) end
      end
    end
  else
    -- intersection avec le cercle : |A + t(B-A)|² = R²
    local a = dx * dx + dy * dy
    if a == 0 then
      if ax * ax + ay * ay > R * R then return nil end
      return ax, ay, bx, by
    end
    local b = 2 * (ax * dx + ay * dy)
    local c = ax * ax + ay * ay - R * R
    local disc = b * b - 4 * a * c
    if disc <= 0 then return nil end
    local s = math.sqrt(disc)
    t0 = math.max(t0, (-b - s) / (2 * a))
    t1 = math.min(t1, (-b + s) / (2 * a))
  end
  if t0 >= t1 then return nil end
  return ax + t0 * dx, ay + t0 * dy, ax + t1 * dx, ay + t1 * dy
end

local function Inside(x, y, R, square)
  if square then return math.abs(x) <= R and math.abs(y) <= R end
  return x * x + y * y <= R * R
end

local function PlayerPos(uiMap)
  if not (C_Map and C_Map.GetPlayerMapPosition) then return nil end
  local pos = C_Map.GetPlayerMapPosition(uiMap, "player")
  if not pos then return nil end
  local x, y
  if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
  return ns.Clean(x), ns.Clean(y)
end

local function IsSquare()
  return GetMinimapShape and GetMinimapShape() == "SQUARE"
end

-- vrai si quelque chose qui change le tracé a bougé depuis le dernier dessin (position, rotation, zoom,
-- taille, réglages) ; on ne redessine pas une minicarte immobile
local last = {}
local dirty = true
function MM.Dirty() dirty = true end
function MM.Changed()
  if dirty then return true end
  local uiMap = ns.Player.Zone()
  local px, py = PlayerPos(uiMap or 0)
  local rot = GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing and ns.Clean(GetPlayerFacing()) or 0
  local zoom, w = Minimap:GetZoom() or 0, Minimap:GetWidth()
  local indoor = IsIndoors and IsIndoors() and true or false
  if uiMap == last.uiMap and px == last.px and py == last.py and rot == last.rot and zoom == last.zoom
    and w == last.w and indoor == last.indoor then
    return false
  end
  last.uiMap, last.px, last.py, last.rot, last.zoom, last.w, last.indoor = uiMap, px, py, rot, zoom, w, indoor
  return true
end

function MM.Draw()
  if not overlay then return end
  dirty, sinceDraw = false, 0
  Clear()
  local s = ns.Settings()
  if not s.show or not s.minimap then return end
  local uiMap = ns.Player.Zone()
  local keys = uiMap and s.routes[uiMap]
  if not keys or #keys == 0 then return end
  local px, py = PlayerPos(uiMap)
  if not px then return end
  local zoom = Minimap:GetZoom() or 0
  local indoor = IsIndoors and IsIndoors()
  local yards = ((indoor and SIZE.indoor or SIZE.outdoor)[zoom] or 466) / 2 -- rayon en yards
  local R = Minimap:GetWidth() / 2                                          -- rayon en pixels
  local k = R / yards
  local square = IsSquare()
  -- minicarte qui tourne : le joueur regarde toujours vers le haut
  local rot = GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing and ns.Clean(GetPlayerFacing()) or 0
  local cs, sn = math.cos(-rot), math.sin(-rot)
  local thick = 2
  for i, key in ipairs(keys) do
    local r = ns.Planner.Result(uiMap, key)
    if r and r.mapW then
      local c = ns.MapUI.COLORS[(i - 1) % #ns.MapUI.COLORS + 1]
      local ox, oy = px * r.mapW, py * r.mapH
      -- yards de la zone (x vers l'est, y vers le sud) -> pixels autour du centre (y vers le haut)
      local function P(x, y)
        local e, n = (x - ox) * k, -(y - oy) * k
        return e * cs - n * sn, e * sn + n * cs
      end
      -- spawns connus
      for _, p in ipairs(r.all) do
        local x, y = P(p.x * r.mapW, p.y * r.mapH)
        if Inside(x, y, R - SPAWN_R, square) then Ring(x, y, SPAWN_R, 8, c, 0.35, 1) end
      end
      -- la boucle
      local pts, pos = r.points, {}
      for j, p in ipairs(pts) do pos[j] = { P(p.x, p.y) } end
      for j = 1, #pts do
        local a, b = pos[j], pos[j % #pts + 1]
        -- le trait s'arrête au bord des cercles des arrêts : rien ne passe sur l'icône du nœud
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local len = math.sqrt(dx * dx + dy * dy)
        local x1, y1, x2, y2
        if len > 2 * STOP_R then
          local ux, uy = dx / len * STOP_R, dy / len * STOP_R
          x1, y1, x2, y2 = MM.Clip(a[1] + ux, a[2] + uy, b[1] - ux, b[2] - uy, R - 2, square)
        end
        if x1 then
          local l = Line()
          l:SetThickness(thick)
          l:SetColorTexture(c[1], c[2], c[3], 0.85)
          l:SetStartPoint("CENTER", overlay, x1, y1)
          l:SetEndPoint("CENTER", overlay, x2, y2)
        end
        if Inside(a[1], a[2], R - STOP_R, square) then Ring(a[1], a[2], STOP_R, 12, c, 0.8, 1.5) end
      end
    end
  end
end

-- les routes de la zone où l'on arrive sont calculées si besoin
function MM.Request()
  local s = ns.Settings()
  local uiMap = ns.Player.Zone()
  local keys = uiMap and s.routes[uiMap]
  if not s.show or not s.minimap or not keys or #keys == 0 then return end
  if not ns.DB() then return end
  for _, key in ipairs(keys) do ns.Planner.Request(uiMap, key, MM.Draw) end
end

function MM.Init()
  if not Minimap then return end
  overlay = CreateFrame("Frame", nil, Minimap)
  overlay:SetAllPoints(Minimap)
  overlay:SetFrameLevel(Minimap:GetFrameLevel() + 5)
  overlay:SetScript("OnUpdate", function(_, dt)
    elapsed, sinceDraw = elapsed + dt, sinceDraw + dt
    if elapsed < UPDATE then return end
    elapsed = 0
    if MM.Changed() or sinceDraw >= FORCE then MM.Draw() end
  end)
  local f = CreateFrame("Frame")
  f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:SetScript("OnEvent", function() MM.Request() end)
end

return MM
