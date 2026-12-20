-- Géométrie : conversion coordonnées monde (ForeverDB `spw`) -> coordonnées carte (0-1),
-- taille des cartes en mètres-yards, et test "ce point est-il dans la zone ?".
-- Module pur (aucune API WoW) : testable hors du jeu.
local _, ns = ...
local Geo = {}
ns.Geo = Geo

-- Lignes `umaa` de ForeverDB (UiMapAssignment du client) :
-- { uiMap, continent, area, uiMinX, uiMinY, uiMaxX, uiMaxY, minX, minY, minZ, maxX, maxY, maxZ }
-- Dans WoW, l'axe X du monde va vers le nord et l'axe Y vers l'ouest :
-- x carte = (maxY - Y) / (maxY - minY), y carte = (maxX - X) / (maxX - minX).
local cache = {}

function Geo.Map(D, uiMap)
  if cache[uiMap] ~= nil then return cache[uiMap] or nil end
  local rows = {}
  for _, r in pairs(D.umaa or {}) do
    if r[1] == uiMap and r[8] and r[11] then rows[#rows + 1] = r end
  end
  if #rows == 0 then cache[uiMap] = false; return nil end
  -- la ligne qui couvre toute la carte (0,0 -> 1,1) donne la taille de la carte en yards
  table.sort(rows, function(a, b)
    return (a[6] - a[4]) * (a[7] - a[5]) > (b[6] - b[4]) * (b[7] - b[5])
  end)
  local main = rows[1]
  local spanX, spanY = (main[6] - main[4]), (main[7] - main[5])
  local m = {
    id = uiMap,
    continent = main[2],
    rows = rows,
    width = (main[12] - main[9]) / spanX,   -- yards pour x carte 0 -> 1
    height = (main[11] - main[8]) / spanY,  -- yards pour y carte 0 -> 1
  }
  m.polys = Geo.ZonePolys(D, uiMap)
  cache[uiMap] = m
  return m
end

function Geo.ResetCache() cache = {} end

-- monde -> carte (0-1), ou nil si le point n'est pas sur cette carte
function Geo.WorldToMap(m, continent, wx, wy)
  if continent ~= m.continent then return nil end
  for _, r in ipairs(m.rows) do
    if wx >= r[8] and wx <= r[11] and wy >= r[9] and wy <= r[12] then
      local u = (r[12] - wy) / (r[12] - r[9])
      local v = (r[11] - wx) / (r[11] - r[8])
      return r[4] + u * (r[6] - r[4]), r[5] + v * (r[7] - r[5])
    end
  end
end

-- contours de la zone (ForeverDB `zbord`, boucles en 0-1000 sur la carte de la zone)
function Geo.ZonePolys(D, uiMap)
  local polys = {}
  for _, z in pairs(D.zbord or {}) do
    if z.ui == uiMap and type(z.m) == "table" then
      for _, loop in ipairs(z.m) do polys[#polys + 1] = loop end
    end
  end
  return polys
end

-- pair-impair sur toutes les boucles (les trous sont gérés naturellement)
function Geo.InZone(m, x, y)
  local polys = m.polys
  if not polys or #polys == 0 then return x >= 0 and x <= 1 and y >= 0 and y <= 1 end
  local px, py = x * 1000, y * 1000
  local inside = false
  for _, p in ipairs(polys) do
    local n = #p
    local jx, jy = p[n - 1], p[n]
    for i = 1, n - 1, 2 do
      local ix, iy = p[i], p[i + 1]
      if ((iy > py) ~= (jy > py)) and (px < (jx - ix) * (py - iy) / (jy - iy) + ix) then
        inside = not inside
      end
      jx, jy = ix, iy
    end
  end
  return inside
end

-- distance en yards entre deux points carte (0-1)
function Geo.Yards(m, x1, y1, x2, y2)
  local dx, dy = (x2 - x1) * m.width, (y2 - y1) * m.height
  return math.sqrt(dx * dx + dy * dy)
end

return Geo
