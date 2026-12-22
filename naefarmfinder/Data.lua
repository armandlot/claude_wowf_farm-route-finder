-- Lecture de ForeverDB : quels farms existent sur une carte, où sont leurs points,
-- et combien rapporte un point (en cuivre). Module pur : la fonction de prix est passée en paramètre.
local _, ns = ...
local Data = {}
ns.Data = Data
local Geo = ns.Geo

Data.KINDS = { "herb", "ore", "skin", "mob" }

-- rangs ForeverDB : 0 normal, 1 élite, 2 élite rare, 3 boss, 4 rare
local RARE_RANK = { [2] = true, [3] = true, [4] = true }

-- zones préparées gardées en mémoire (1 à 2 Mo chacune) : les plus récentes seulement
local ZONE_CACHE_MAX = 12
local zoneCache, zoneOrder = {}, {}
function Data.ResetCache() zoneCache, zoneOrder = {}, {} end
-- la zone si elle est déjà préparée, sans calcul
function Data.Peek(uiMap, faction) return zoneCache[uiMap .. ":" .. tostring(faction)] end
local function Remember(ck, z)
  zoneCache[ck] = z
  zoneOrder[#zoneOrder + 1] = ck
  while #zoneOrder > ZONE_CACHE_MAX do zoneCache[table.remove(zoneOrder, 1)] = nil end
end

-- index inverse "pnj -> peaux" de la table `skin` ({ item = { npc, chance, npc, chance, ... } })
local skinByNpc
local function SkinIndex(D)
  if skinByNpc then return skinByNpc end
  skinByNpc = {}
  for item, r in pairs(D.skin or {}) do
    for i = 1, #r - 1, 2 do
      local l = skinByNpc[r[i]] or {}
      l[#l + 1] = { item = item, chance = (r[i + 1] or 0) / 10000 }
      skinByNpc[r[i]] = l
    end
  end
  return skinByNpc
end

-- points (0-1) d'une clé "o123" / "c123" sur la carte, limités à la zone
local function KeyPoints(D, m, key)
  local out = {}
  for _, g in ipairs((D.spw and D.spw[key]) or {}) do
    if g[1] == m.continent then
      for i = 2, #g - 1, 2 do
        local x, y = Geo.WorldToMap(m, g[1], g[i], g[i + 1])
        if x and Geo.InZone(m, x, y) then out[#out + 1] = { x = x, y = y } end
      end
    end
  end
  -- `spm` : positions relevées en jeu (0-1000), ajoutées si elles ne doublonnent pas un spawn connu
  local sm = D.spm and D.spm[key] and D.spm[key][m.id]
  if sm then
    for i = 1, #sm - 1, 2 do
      local x, y = sm[i] / 1000, sm[i + 1] / 1000
      local dup = false
      for _, p in ipairs(out) do
        if math.abs(p.x - x) < 0.015 and math.abs(p.y - y) < 0.015 then dup = true; break end
      end
      if not dup and Geo.InZone(m, x, y) then out[#out + 1] = { x = x, y = y } end
    end
  end
  return out
end

-- Tout ce qu'on peut farmer sur une carte, regroupé par nom.
-- opts.faction = "Alliance" / "Horde" (les PNJ amicaux sont ignorés pour le farm de mobs)
-- opts.yield : appelée régulièrement (calcul en tâche de fond) ; opts.noCache : ne pas garder le résultat
function Data.Zone(D, uiMap, opts)
  opts = opts or {}
  local ck = uiMap .. ":" .. tostring(opts.faction)
  if zoneCache[ck] then return zoneCache[ck] end
  local steps = 0
  local function tick()
    steps = steps + 1
    if opts.yield and steps % 400 == 0 then opts.yield() end
  end
  local m = Geo.Map(D, uiMap)
  if not m then return nil end

  local z = { map = m, farms = { herb = {}, ore = {}, skin = {}, mob = {} }, points = {}, drops = {} }
  local groups = {}
  local function add(kind, name, id, key, extra)
    local gk = kind .. ":" .. name
    local f = groups[gk]
    if not f then
      f = { key = gk, kind = kind, name = name, ids = {}, keys = {}, count = 0 }
      groups[gk] = f
      table.insert(z.farms[kind], f)
    end
    f.ids[#f.ids + 1] = id
    f.keys[#f.keys + 1] = key
    f.count = f.count + #z.points[key]
    if extra then for k, v in pairs(extra) do
      if k == "minLv" then f.minLv = math.min(f.minLv or v, v)
      elseif k == "maxLv" then f.maxLv = math.max(f.maxLv or v, v)
      elseif k == "elite" then f.elite = f.elite or v
      else f[k] = v end
    end end
  end

  -- herbes et minerais (`gnode`)
  for obj, g in pairs(D.gnode or {}) do
    if (g.k == "h" or g.k == "m") and g.z and g.z[uiMap] then
      local key = "o" .. obj
      z.points[key] = z.points[key] or KeyPoints(D, m, key)
      if #z.points[key] > 0 then
        local name = (D.obj[obj] and D.obj[obj][1]) or key
        add(g.k == "h" and "herb" or "ore", name, obj, key, { skill = g.sk })
      end
    end
  end

  -- créatures présentes dans la zone
  local skins = SkinIndex(D)
  local myLetter = opts.faction == "Alliance" and "A" or opts.faction == "Horde" and "H" or nil
  local inZone = {}
  for key in pairs(D.spw or {}) do
    tick()
    if key:byte(1) == 99 then -- "c"
      local npc = tonumber(key:sub(2))
      local r = npc and D.npc[npc]
      if r and not RARE_RANK[r[5] or 0] then
        local pts = KeyPoints(D, m, key)
        if #pts > 0 then z.points[key] = pts; inZone[npc] = r end
      end
    end
  end
  for key, maps in pairs(D.spm or {}) do
    tick()
    if key:byte(1) == 99 and maps[uiMap] and not z.points[key] then
      local npc = tonumber(key:sub(2))
      local r = npc and D.npc[npc]
      if r and not RARE_RANK[r[5] or 0] then
        local pts = KeyPoints(D, m, key)
        if #pts > 0 then z.points[key] = pts; inZone[npc] = r end
      end
    end
  end

  -- butin des créatures de la zone (index inverse de `drop`, limité à la zone)
  for item, r in pairs(D.drop or {}) do
    tick()
    for i = 1, #r - 1, 2 do
      local npc = r[i]
      if inZone[npc] and (r[i + 1] or 0) > 0 then
        local l = z.drops[npc] or {}
        l[#l + 1] = { item = item, chance = r[i + 1] / 10000 }
        z.drops[npc] = l
      end
    end
  end

  for npc, r in pairs(inZone) do
    local key = "c" .. npc
    local extra = { minLv = r[3] or 0, maxLv = r[4] or r[3] or 0, elite = (r[5] == 1) }
    if skins[npc] then add("skin", r[1], npc, key, extra) end
    local friendly = myLetter and D.nfac and D.nfac[npc] and D.nfac[npc]:find(myLetter, 1, true)
    local worth = (D.gold and D.gold[npc]) or z.drops[npc]
    if not friendly and worth then add("mob", r[1], npc, key, extra) end
  end

  -- un mob présent à 1 ou 2 exemplaires (PNJ nommé, rare...) ne se farme pas en boucle
  for _, kind in ipairs({ "skin", "mob" }) do
    local kept = {}
    for _, f in ipairs(z.farms[kind]) do if f.count >= (opts.minSpawns or 3) then kept[#kept + 1] = f end end
    z.farms[kind] = kept
  end
  for _, kind in ipairs(Data.KINDS) do
    table.sort(z.farms[kind], function(a, b) return a.name < b.name end)
  end
  -- niveau de la zone : le quart le plus bas des niveaux de ses mobs (sert aux nœuds sans compétence connue)
  local lv = {}
  for _, f in ipairs(z.farms.mob) do if f.minLv and f.minLv > 0 then lv[#lv + 1] = f.minLv end end
  if #lv > 0 then
    table.sort(lv)
    z.level = lv[math.max(1, math.floor(#lv / 4))]
    for _, kind in ipairs({ "herb", "ore" }) do
      for _, f in ipairs(z.farms[kind]) do if not f.skill or f.skill == 0 then f.zoneLv = z.level end end
    end
  end
  if not opts.noCache then Remember(ck, z) end
  return z
end

-- tous les points d'un farm (0-1)
function Data.Points(z, farm)
  local out = {}
  for _, key in ipairs(farm.keys) do
    for _, p in ipairs(z.points[key] or {}) do out[#out + 1] = { x = p.x, y = p.y } end
  end
  return out
end

-- chance qu'un objet de récolte `obj` donne `item` (table `odrop`), 0-1, ou nil si inconnue
local function ObjChance(D, obj, item)
  local r = D.odrop and D.odrop[item]
  if not r then return nil end
  for i = 1, #r - 1, 2 do
    if r[i] == obj then return (r[i + 1] or 0) > 0 and r[i + 1] / 10000 or nil end
  end
end

-- Valeur attendue (cuivre) d'une visite d'un point : un nœud récolté ou un mob tué.
-- price(itemID) -> cuivre ou nil. Renvoie la valeur et le détail { {item, chance, qty, unit}, ... }.
function Data.Value(D, z, farm, price, opts)
  opts = opts or {}
  local total, weight, detail = 0, 0, {}
  local function line(item, chance, qty)
    local unit = price(item) or 0
    detail[item] = detail[item] or { item = item, chance = 0, qty = qty, unit = unit, n = 0 }
    local d = detail[item]
    d.chance, d.n = d.chance + chance, d.n + 1
    return chance * qty * unit
  end

  for i, id in ipairs(farm.ids) do
    local w = #(z.points[farm.keys[i]] or {})
    if w > 0 then
      local v = 0
      if farm.kind == "herb" or farm.kind == "ore" then
        local g = D.gnode[id]
        local best, bestItem = -1, nil
        for _, item in ipairs(g.i or {}) do
          local c = ObjChance(D, id, item)
          if c and c > best then best, bestItem = c, item end
        end
        bestItem = bestItem or (g.i and g.i[1])
        for _, item in ipairs(g.i or {}) do
          local c = ObjChance(D, id, item) or (item == bestItem and 1 or nil)
          if c then v = v + line(item, c, item == bestItem and (opts.stack or 1.5) or 1) end
        end
      elseif farm.kind == "skin" then
        for _, s in ipairs(SkinIndex(D)[id] or {}) do v = v + line(s.item, s.chance, 1) end
      else -- mob
        local gold = D.gold and D.gold[id]
        if gold then v = v + gold[1] end
        for _, d in ipairs(z.drops[id] or {}) do v = v + line(d.item, d.chance, 1) end
        if opts.withSkin then
          for _, s in ipairs(SkinIndex(D)[id] or {}) do v = v + line(s.item, s.chance, 1) end
        end
      end
      total, weight = total + v * w, weight + w
    end
  end

  local list = {}
  for _, d in pairs(detail) do
    d.chance = d.chance / d.n
    d.n = nil
    list[#list + 1] = d
  end
  table.sort(list, function(a, b) return a.chance * a.qty * a.unit > b.chance * b.qty * b.unit end)
  if weight == 0 then return 0, list end
  return total / weight, list
end

-- temps de réapparition (s) : médiane des relevés `resp` des PNJ du farm, sinon la valeur par défaut
function Data.Respawn(D, farm, default)
  if farm.kind == "herb" or farm.kind == "ore" then return default end
  local l = {}
  for _, id in ipairs(farm.ids) do
    local r = D.resp and D.resp["c" .. id]
    if r then l[#l + 1] = r end
  end
  if #l == 0 then return default end
  table.sort(l)
  return l[math.floor((#l + 1) / 2)]
end

return Data
