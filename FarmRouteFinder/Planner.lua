-- Fait le lien entre les données, les prix et le moteur de route ; calcule les routes en tâche de fond
-- (quelques millisecondes par image) pour ne jamais figer le jeu.
local _, ns = ...
local Planner = {}
ns.Planner = Planner

local results = {}   -- [uiMap .. "|" .. farmKey] = résultat
local queue = {}     -- tâches en attente
local running
local BUDGET_MS = 8

function Planner.Invalidate()
  results = {}
  ns.Prices.Reset()
end

function Planner.Result(uiMap, farmKey) return results[uiMap .. "|" .. farmKey] end

function Planner.Zone(uiMap)
  local D = ns.DB()
  if not D then return nil end
  return ns.Data.Zone(D, uiMap, { faction = UnitFactionGroup("player") })
end

function Planner.FindFarm(z, farmKey)
  local kind = farmKey:match("^(%a+):")
  for _, f in ipairs((kind and z.farms[kind]) or {}) do
    if f.key == farmKey then return f end
  end
end

local function IsGather(f) return f.kind == "herb" or f.kind == "ore" end

-- options du moteur de route d'après les réglages
function Planner.Options(f)
  local s = ns.Settings()
  return {
    speed = 7 * (1 + s.mount / 100),
    detour = s.detour,
    handle = IsGather(f) and s.gatherTime or s.killTime,
    respawn = ns.Data.Respawn(ForeverDB, f, IsGather(f) and s.nodeRespawn or s.mobRespawn),
    minLoop = s.minLoop * 60,
  }
end

-- valeur d'une visite (cuivre) et détail par objet
function Planner.Value(z, f)
  local s = ns.Settings()
  local per, detail = ns.Data.Value(ForeverDB, z, f, ns.Prices.Get, { stack = s.stack, withSkin = s.mobSkin })
  if IsGather(f) then per = per * s.occupancy end
  return per, detail
end

local function Job(uiMap, farmKey)
  local z = Planner.Zone(uiMap)
  local f = z and Planner.FindFarm(z, farmKey)
  if not f then return nil end
  local per, detail = Planner.Value(z, f)
  -- les objets pas encore en cache côté client n'ont pas de prix marchand : on attend leur chargement (3 s max)
  if #ns.Prices.Missing(detail) > 0 then
    local deadline = GetTime() + 3
    while #ns.Prices.Missing(detail) > 0 and GetTime() < deadline do coroutine.yield("wait") end
    ns.Prices.Forget(detail)
    per, detail = Planner.Value(z, f)
  end
  local pts = {}
  for _, p in ipairs(ns.Data.Points(z, f)) do
    pts[#pts + 1] = { x = p.x * z.map.width, y = p.y * z.map.height, v = per }
  end
  local o = Planner.Options(f)
  o.yield = coroutine.yield
  local r = ns.Route.Solve(pts, o)
  if r then
    -- retour en coordonnées carte (0-1) pour l'affichage
    for _, p in ipairs(r.points) do p.mx, p.my = p.x / z.map.width, p.y / z.map.height end
    r.perVisit, r.detail, r.farm, r.opts = per, detail, f, o
    r.all = ns.Data.Points(z, f)
  end
  return r
end

local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self)
  local start = debugprofilestop()
  while debugprofilestop() - start < BUDGET_MS do
    if not running then
      running = table.remove(queue, 1)
      if not running then self:Hide(); return end
      local job = running
      job.co = coroutine.create(function() return Job(job.uiMap, job.farmKey) end)
    end
    local ok, res = coroutine.resume(running.co)
    if ok and res == "wait" and coroutine.status(running.co) ~= "dead" then
      return -- on attend le serveur : on reprend à l'image suivante
    elseif not ok then
      ns.Print(string.format(ns.L.CALC_ERROR, tostring(res)))
      running = nil
    elseif coroutine.status(running.co) == "dead" then
      results[running.uiMap .. "|" .. running.farmKey] = res or false
      local cb = running.done
      running = nil
      if cb then cb(res) end
    end
  end
end)

-- demande le calcul d'une route ; done(résultat) est appelé quand il est prêt
function Planner.Request(uiMap, farmKey, done)
  local r = results[uiMap .. "|" .. farmKey]
  if r ~= nil then if done then done(r) end; return end
  for _, j in ipairs(queue) do if j.uiMap == uiMap and j.farmKey == farmKey then return end end
  if running and running.uiMap == uiMap and running.farmKey == farmKey then return end
  queue[#queue + 1] = { uiMap = uiMap, farmKey = farmKey, done = done }
  runner:Show()
end

function Planner.Busy() return running ~= nil or #queue > 0 end
