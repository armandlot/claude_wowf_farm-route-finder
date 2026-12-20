-- Simulation hors jeu : liste les farms d'une carte et calcule une boucle, avec un rendu SVG.
-- Usage : lua5.1 tools/simulate.lua <dossier forever-db> <uiMap> [type] [nom] [faction] [sortie.svg]
--   sans type : liste les farms de la carte ; type = herb | ore | skin | mob
-- Prix hors jeu : prix de vente au marchand (ForeverDB `iprice`), multiplié par PRICE_MULT (approximation
-- grossière de l'hôtel des ventes, à remplacer par un vrai fichier de prix).
local dir, uiMap, kind, name, faction, out = arg[1], tonumber(arg[2]), arg[3], arg[4], arg[5] or "Alliance", arg[6]
local D = dofile("tools/fdb_load.lua")(dir)
local ns = {}
for _, f in ipairs({ "Geo", "Data", "Route" }) do assert(loadfile("FarmRouteFinder/" .. f .. ".lua"))("FarmRouteFinder", ns) end
local Data, Route, Geo = ns.Data, ns.Route, ns.Geo
local MULT = tonumber(os.getenv("PRICE_MULT") or "4")
local function price(item) local p = D.iprice and D.iprice[item]; return p and p[2] and p[2] * MULT or nil end
local function money(c)
  c = math.floor(c + 0.5)
  if c >= 10000 then return string.format("%d po %02d pa", math.floor(c / 10000), math.floor(c / 100) % 100) end
  return string.format("%d pa %02d pc", math.floor(c / 100), c % 100)
end

local t0 = os.clock()
local z = assert(Data.Zone(D, uiMap, { faction = faction }), "carte inconnue")
print(string.format("%s (%d) : %.0f x %.0f yards, zone lue en %.2f s", D.umap[uiMap] and D.umap[uiMap][1] or "?", uiMap,
  z.map.width, z.map.height, os.clock() - t0))

local opts = { speed = 11.2, detour = 1.25, minLoop = 360 }
local function solve(f)
  local per = Data.Value(D, z, f, price, { stack = 1.5 })
  local occ = (f.kind == "herb" or f.kind == "ore") and 0.5 or 1
  local pts = {}
  for _, p in ipairs(Data.Points(z, f)) do
    pts[#pts + 1] = { x = p.x * z.map.width, y = p.y * z.map.height, v = per * occ }
  end
  local o = {}
  for k, v in pairs(opts) do o[k] = v end
  o.handle = (f.kind == "herb" or f.kind == "ore") and 5 or 25
  o.respawn = Data.Respawn(D, f, 300)
  return Route.Solve(pts, o), per
end

if not kind then
  for _, k in ipairs(Data.KINDS) do
    print("== " .. k .. " (" .. #z.farms[k] .. ")")
    for i, f in ipairs(z.farms[k]) do
      if i > 25 then print("   ..."); break end
      local per = Data.Value(D, z, f, price, { stack = 1.5 })
      print(string.format("   %-32s %4d points  %s/visite  niv %s-%s", f.name, f.count, money(per), f.minLv or "", f.maxLv or ""))
    end
  end
  return
end

local farm
for _, f in ipairs(z.farms[kind]) do if f.name == name then farm = f end end
assert(farm, "farm introuvable : " .. tostring(name))
local t1 = os.clock()
local r, per = solve(farm)
print(string.format("%s : %d points dans la zone, %d candidats après fusion", farm.name, farm.count, r.candidates))
print(string.format("boucle : %d arrêts, %.0f yards, %.1f min, %s par boucle, %s/h%s  (calcul %.2f s)",
  #r.points, r.length, r.time / 60, money(r.value), money(r.rate), r.short and " [COURTE]" or "", os.clock() - t1))
print("croisements :", Route.HasCrossing(r.points) and "OUI" or "non")

if out then
  local W, H = 1000, math.floor(1000 * z.map.height / z.map.width)
  local s = { string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" style="background:#1d2327">', W, H) }
  for _, loop in ipairs(z.map.polys) do
    local pp = {}
    for i = 1, #loop - 1, 2 do pp[#pp + 1] = string.format("%.1f,%.1f", loop[i] / 1000 * W, loop[i + 1] / 1000 * H) end
    s[#s + 1] = '<polygon points="' .. table.concat(pp, " ") .. '" fill="#2c3a2f" stroke="#7a8b6f" stroke-width="2"/>'
  end
  for _, p in ipairs(Data.Points(z, farm)) do
    s[#s + 1] = string.format('<circle cx="%.1f" cy="%.1f" r="3" fill="#9aa"/>', p.x * W, p.y * H)
  end
  local pp = {}
  for _, p in ipairs(r.points) do pp[#pp + 1] = string.format("%.1f,%.1f", p.x / z.map.width * W, p.y / z.map.height * H) end
  s[#s + 1] = '<polygon points="' .. table.concat(pp, " ") .. '" fill="none" stroke="#ffcc33" stroke-width="3"/>'
  for _, p in ipairs(r.points) do
    s[#s + 1] = string.format('<circle cx="%.1f" cy="%.1f" r="6" fill="#ffcc33" stroke="#000"/>', p.x / z.map.width * W, p.y / z.map.height * H)
  end
  s[#s + 1] = string.format('<text x="10" y="24" fill="#fff" font-family="sans-serif" font-size="18">%s - %d arrets, %.1f min, %s/h</text>',
    farm.name, #r.points, r.time / 60, money(r.rate))
  s[#s + 1] = "</svg>"
  local fh = assert(io.open(out, "w")); fh:write(table.concat(s, "\n")); fh:close()
  print("SVG : " .. out)
end
