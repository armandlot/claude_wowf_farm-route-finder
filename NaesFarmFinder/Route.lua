-- Calcul de la boucle de farm. Module pur (aucune API WoW), testé hors du jeu (tools/test_route.lua).
--
-- Entrée : points { {x, y, v} } en yards (v = valeur en cuivre d'une visite), et des options :
--   speed     vitesse de déplacement (yards/s)
--   detour    facteur appliqué à la ligne droite (relief, contournements), 1.25 par défaut
--   handle    secondes passées sur chaque point (récolte, ou tuer + dépecer)
--   respawn   secondes avant qu'un point revienne : on ne gagne v en entier que si la boucle dure au moins ça
--   minLoop   durée minimale d'une boucle (s), pour limiter les changements de couche (layer)
--   merge     rayon (yards) en dessous duquel deux points sont fusionnés (30 par défaut)
--   yield     fonction appelée régulièrement (pour découper le calcul sur plusieurs images en jeu)
--
-- Objectif : maximiser l'or par heure, avec une boucle simple (sans croisement) d'au moins minLoop.
-- Méthode : plusieurs "graines" dans les coins les plus riches ; autour de chacune, des sous-ensembles de
-- taille croissante ; tournée = enveloppe convexe + insertion la moins chère + 2-opt (supprime les
-- croisements) ; puis on retire les points dont le détour coûte plus qu'il ne rapporte.
local _, ns = ...
local Route = {}
if ns then ns.Route = Route end

local sqrt, max, min, floor = math.sqrt, math.max, math.min, math.floor

local function dist(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return sqrt(dx * dx + dy * dy)
end

local ops = 0
local yieldFn
local function tick(n)
  ops = ops + (n or 1)
  if yieldFn and ops > 4000 then ops = 0; yieldFn() end
end

-- fusionne les points à moins de r yards (la valeur s'additionne, la position est le barycentre pondéré)
function Route.Merge(pts, r)
  local out = {}
  local cell = {}
  local function ck(x, y) return floor(x / r) .. ":" .. floor(y / r) end
  for _, p in ipairs(pts) do
    local cx, cy = floor(p.x / r), floor(p.y / r)
    local hit
    for dx = -1, 1 do for dy = -1, 1 do
      local l = cell[(cx + dx) .. ":" .. (cy + dy)]
      if l then for _, q in ipairs(l) do
        if not hit and dist(p, q) < r then hit = q end
      end end
    end end
    if hit then
      local w = hit.n + 1
      hit.x, hit.y = (hit.x * hit.n + p.x) / w, (hit.y * hit.n + p.y) / w
      hit.n, hit.v = w, hit.v + p.v
    else
      local q = { x = p.x, y = p.y, v = p.v, n = 1 }
      out[#out + 1] = q
      local k = ck(p.x, p.y)
      cell[k] = cell[k] or {}
      table.insert(cell[k], q)
    end
    tick()
  end
  return out
end

-- enveloppe convexe (chaîne monotone), indices dans pts
local function Hull(pts, idx)
  local s = {}
  for i, k in ipairs(idx) do s[i] = k end
  table.sort(s, function(a, b)
    local p, q = pts[a], pts[b]
    if p.x ~= q.x then return p.x < q.x end
    return p.y < q.y
  end)
  if #s < 3 then return s end
  local function cross(o, a, b)
    local O, A, B = pts[o], pts[a], pts[b]
    return (A.x - O.x) * (B.y - O.y) - (A.y - O.y) * (B.x - O.x)
  end
  local lower, upper = {}, {}
  for _, k in ipairs(s) do
    while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], k) <= 0 do table.remove(lower) end
    lower[#lower + 1] = k
  end
  for i = #s, 1, -1 do
    local k = s[i]
    while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], k) <= 0 do table.remove(upper) end
    upper[#upper + 1] = k
  end
  table.remove(lower); table.remove(upper)
  for _, k in ipairs(upper) do lower[#lower + 1] = k end
  return lower
end

-- tournée fermée sur les indices idx : enveloppe convexe puis insertion la moins chère
local function BuildTour(pts, idx)
  if #idx <= 3 then local t = {}; for i, k in ipairs(idx) do t[i] = k end; return t end
  local tour = Hull(pts, idx)
  local inTour = {}
  for _, k in ipairs(tour) do inTour[k] = true end
  local rest = {}
  for _, k in ipairs(idx) do if not inTour[k] then rest[#rest + 1] = k end end
  -- insertion la moins chère, en prenant à chaque fois le point dont l'insertion coûte le moins
  while #rest > 0 do
    local bestCost, bestR, bestPos = math.huge, nil, nil
    for ri, k in ipairs(rest) do
      local p = pts[k]
      for i = 1, #tour do
        local a, b = pts[tour[i]], pts[tour[i % #tour + 1]]
        local c = dist(a, p) + dist(p, b) - dist(a, b)
        if c < bestCost then bestCost, bestR, bestPos = c, ri, i end
      end
      tick(#tour)
    end
    table.insert(tour, bestPos + 1, rest[bestR])
    table.remove(rest, bestR)
  end
  return tour
end

-- 2-opt : inverse des segments tant que ça raccourcit (supprime aussi tous les croisements)
local function TwoOpt(pts, tour)
  local n = #tour
  if n < 4 then return tour end
  local improved, passes = true, 0
  while improved and passes < 50 do
    improved, passes = false, passes + 1
    for i = 1, n - 2 do
      local a, b = pts[tour[i]], pts[tour[i + 1]]
      for j = i + 2, (i == 1) and n - 1 or n do
        local c, d = pts[tour[j]], pts[tour[j % n + 1]]
        local delta = dist(a, c) + dist(b, d) - dist(a, b) - dist(c, d)
        if delta < -1e-6 then
          local lo, hi = i + 1, j
          while lo < hi do tour[lo], tour[hi] = tour[hi], tour[lo]; lo, hi = lo + 1, hi - 1 end
          improved = true
          a, b = pts[tour[i]], pts[tour[i + 1]]
        end
      end
      tick(n)
    end
  end
  return tour
end

local function Length(pts, tour)
  local L, n = 0, #tour
  if n < 2 then return 0 end
  for i = 1, n do L = L + dist(pts[tour[i]], pts[tour[i % n + 1]]) end
  return L
end

-- durée d'une boucle, valeur récoltée par boucle et or par heure
local function Evaluate(pts, tour, o)
  local L = Length(pts, tour) * o.detour
  local V = 0
  for _, k in ipairs(tour) do V = V + pts[k].v end
  local T = L / o.speed + #tour * o.handle
  if T <= 0 then return { length = L, time = 0, value = 0, rate = 0 } end
  local fill = o.respawn > 0 and min(1, T / o.respawn) or 1
  return { length = L, time = T, value = V * fill, rate = V * fill / T * 3600 }
end

-- retire les points qui font baisser l'or/h, tant que la boucle reste >= minLoop
local function Prune(pts, tour, o)
  local ev = Evaluate(pts, tour, o)
  local changed = true
  while changed and #tour > 3 do
    changed = false
    local n = #tour
    local bestGain, bestI = 0, nil
    for i = 1, n do
      local a, p, b = pts[tour[(i - 2) % n + 1]], pts[tour[i]], pts[tour[i % n + 1]]
      local saved = (dist(a, p) + dist(p, b) - dist(a, b)) * o.detour / o.speed + o.handle
      local T2 = ev.time - saved
      if T2 >= o.minLoop then
        local fill = o.respawn > 0 and min(1, T2 / o.respawn) or 1
        local V2 = (ev.value / max(1e-9, (o.respawn > 0 and min(1, ev.time / o.respawn) or 1)) - p.v) * fill
        local r2 = V2 / T2 * 3600
        if r2 - ev.rate > bestGain then bestGain, bestI = r2 - ev.rate, i end
      end
    end
    tick(n)
    if bestI then
      table.remove(tour, bestI)
      ev = Evaluate(pts, tour, o)
      changed = true
    end
  end
  return tour, ev
end

local function Defaults(o)
  o = o or {}
  return {
    speed = o.speed or 11.2, detour = o.detour or 1.25, handle = o.handle or 5,
    respawn = o.respawn or 0, minLoop = o.minLoop or 360, merge = o.merge or 30,
    seeds = o.seeds or 8, seedRadius = o.seedRadius or 250, yield = o.yield,
  }
end

-- Résout la boucle. Renvoie { points = { {x, y, v, n} dans l'ordre }, length, time, value, rate, short }
-- short = true quand même tous les points ne suffisent pas à atteindre minLoop.
function Route.Solve(input, opts)
  local o = Defaults(opts)
  yieldFn, ops = o.yield, 0
  local pts = Route.Merge(input, o.merge)
  local n = #pts
  if n == 0 then yieldFn = nil; return nil end

  -- graines : les points dont le voisinage (seedRadius) vaut le plus, espacées d'au moins seedRadius
  local dens = {}
  for i = 1, n do
    local s = 0
    for j = 1, n do if dist(pts[i], pts[j]) <= o.seedRadius then s = s + pts[j].v end end
    dens[i] = s
    tick(n)
  end
  local order = {}
  for i = 1, n do order[i] = i end
  table.sort(order, function(a, b) return dens[a] > dens[b] end)
  local seeds = {}
  for _, i in ipairs(order) do
    local ok = true
    for _, s in ipairs(seeds) do if dist(pts[i], pts[s]) < o.seedRadius then ok = false; break end end
    if ok then seeds[#seeds + 1] = i end
    if #seeds >= o.seeds then break end
  end

  -- tailles de sous-ensembles essayées : croissance géométrique jusqu'à n
  local sizes, s = {}, 4
  while s < n do sizes[#sizes + 1] = s; s = floor(s * 1.4) + 1 end
  sizes[#sizes + 1] = n

  local best
  local function consider(tour, ev)
    if ev.time >= o.minLoop and (not best or ev.rate > best.ev.rate) then
      local copy = {}
      for i, k in ipairs(tour) do copy[i] = k end
      best = { tour = copy, ev = ev }
    end
  end

  for _, seed in ipairs(seeds) do
    local near = {}
    for i = 1, n do near[i] = i end
    table.sort(near, function(a, b) return dist(pts[a], pts[seed]) < dist(pts[b], pts[seed]) end)
    local worse = 0
    local lastRate
    for _, size in ipairs(sizes) do
      local idx = {}
      for i = 1, size do idx[i] = near[i] end
      local tour = TwoOpt(pts, BuildTour(pts, idx))
      local ev = Evaluate(pts, tour, o)
      if ev.time >= o.minLoop then
        local pruned, pev = Prune(pts, tour, o)
        local before = {}
        for i, k in ipairs(pruned) do before[i] = k end
        local untangled = TwoOpt(pts, pruned)
        local uev = Evaluate(pts, untangled, o)
        -- le 2-opt raccourcit : si la boucle passe sous minLoop, on garde la version d'avant
        if uev.time >= o.minLoop then consider(untangled, uev) else consider(before, pev) end
        -- on arrête d'agrandir quand l'or/h baisse deux fois de suite
        if lastRate and pev.rate < lastRate then worse = worse + 1 else worse = 0 end
        lastRate = pev.rate
        if worse >= 2 then break end
      end
    end
  end

  local short = false
  if not best then
    -- la zone entière ne suffit pas à faire une boucle de minLoop : on prend tout
    local idx = {}
    for i = 1, n do idx[i] = i end
    local tour = TwoOpt(pts, BuildTour(pts, idx))
    best = { tour = tour, ev = Evaluate(pts, tour, o) }
    short = true
  end
  local ev = best.ev
  local out = {}
  for i, k in ipairs(best.tour) do out[i] = pts[k] end
  yieldFn = nil
  return { points = out, length = ev.length, time = ev.time, value = ev.value, rate = ev.rate, short = short,
    candidates = n }
end

-- Estimation rapide de l'or/h d'un farm, sans construire la boucle (pour classer les zones entre elles).
-- On prend les points les plus serrés (distance au plus proche voisin) jusqu'à remplir minLoop ; le pas
-- moyen d'une boucle est compté 1,4 fois cette distance. Renvoie { rate, short } ou nil.
function Route.Estimate(input, opts)
  local o = Defaults(opts)
  yieldFn, ops = o.yield, 0
  local pts = Route.Merge(input, o.merge)
  local n = #pts
  if n == 0 then yieldFn = nil; return nil end
  local steps = {}
  for i = 1, n do
    local best = math.huge
    for j = 1, n do
      if j ~= i then local d = dist(pts[i], pts[j]); if d < best then best = d end end
    end
    if best == math.huge then best = 0 end
    steps[i] = { t = o.handle + 1.4 * best * o.detour / o.speed, v = pts[i].v }
    tick(n)
  end
  table.sort(steps, function(a, b) return a.t < b.t end)
  local T, V, short = 0, 0, true
  for _, s in ipairs(steps) do
    T, V = T + s.t, V + s.v
    if T >= o.minLoop then short = false; break end
  end
  yieldFn = nil
  if T <= 0 then return nil end
  local fill = o.respawn > 0 and min(1, T / o.respawn) or 1
  return { rate = V * fill / T * 3600, short = short }
end

-- vrai si deux segments de la boucle se croisent (pour les tests)
function Route.HasCrossing(points)
  local n = #points
  local function ccw(a, b, c) return (c.y - a.y) * (b.x - a.x) > (b.y - a.y) * (c.x - a.x) end
  for i = 1, n do
    local a, b = points[i], points[i % n + 1]
    for j = i + 2, n do
      if not (i == 1 and j == n) then
        local c, d = points[j], points[j % n + 1]
        if ccw(a, c, d) ~= ccw(b, c, d) and ccw(a, b, c) ~= ccw(a, b, d) then return true end
      end
    end
  end
  return false
end

return Route
