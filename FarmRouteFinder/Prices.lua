-- Prix des objets (cuivre). Sources, dans l'ordre en mode "auto" :
--   1. TradeSkillMaster  : API publique TSM_API.GetCustomPriceValue (données de l'appli TSM, mises à jour hors jeu)
--   2. Forever Profiteer : prix de l'hôtel des ventes que son appli de bureau met à jour toutes les heures
--                          (fonctions internes de l'addon : pas d'API publique documentée, tout appel est protégé)
--   3. Auctionator       : API publique Auctionator.API.v1 (tes propres scans de l'hôtel des ventes)
--   3. Umbral Market     : table de secours embarquée UmbralMarketFallback (fichier généré par tools/, si présent)
--   4. ForeverDB_Full    : relevés d'hôtel des ventes partagés par les joueurs (seulement si l'addon est déjà chargé)
--   5. Marchand          : prix de vente au PNJ (le minimum garanti)
-- Le prix retenu est max(prix HV - commission, prix marchand).
local _, ns = ...
local Prices = {}
ns.Prices = Prices

local cache = {}
function Prices.Reset() cache = {} end

local function TSM(item, s)
  if not (TSM_API and TSM_API.GetCustomPriceValue) then return nil end
  local ok, v = pcall(TSM_API.GetCustomPriceValue, s.tsmSource, "i:" .. item)
  return ok and type(v) == "number" and v > 0 and v or nil
end

-- Forever Profiteer : prix de vente unitaire avant commission (Prices.Sell), sinon le prix de mise en vente
-- de son analyseur (Analyzer.SaleAt). Rien n'est copié : lu en jeu, comme TSM ou Auctionator.
local function FP_(item)
  local FP = _G.ForeverProfiteer
  if type(FP) ~= "table" then return nil end
  local P, A = FP.Prices, FP.Analyzer
  if type(P) == "table" and type(P.Sell) == "function" then
    local ok, v = pcall(P.Sell, item, nil)
    if ok and type(v) == "number" and v > 0 then return v end
  end
  if type(A) == "table" and type(A.SaleAt) == "function" then
    local here = false
    if type(P) == "table" and type(P.AtBlackwaterAH) == "function" then
      local ok, v = pcall(P.AtBlackwaterAH)
      here = ok and v and true or false
    end
    local ok, s = pcall(A.SaleAt, item, nil, 1, here, nil)
    if ok and type(s) == "table" and type(s.listEach) == "number" and s.listEach > 0 then return s.listEach end
  end
  return nil
end

local function Auctionator_(item)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.GetAuctionPriceByItemID) then return nil end
  local ok, v = pcall(api.GetAuctionPriceByItemID, "FarmRouteFinder", item)
  return ok and type(v) == "number" and v > 0 and v or nil
end

local RULESET_UMBRAL = { Normal = "pve", PvP = "pvp", Roleplay = "rp", ["RP-PvP"] = "rppvp" }
local function Umbral(item, s)
  local all = UmbralMarketFallback
  local t = all and all[s.region .. "-" .. (RULESET_UMBRAL[s.ruleset] or "pve")]
  if not t then return nil end
  local side = (UnitFactionGroup("player") or "Alliance"):lower()
  local v = (t[side] and t[side][item]) or (t.blackwater and t.blackwater[item])
  return type(v) == "number" and v > 0 and v or nil
end

-- ForeverDB_Full : ahprice[house][item] = { dernier jour, médiane, min, quantité, médiane 7 j, médiane 30 j, jours vus }
-- On prend la médiane (sur 7 jours si possible) des hôtels des ventes du même type de royaume et de la même faction.
local function FDB(item, s)
  local F = ForeverDBFull
  if not (F and F.ahprice and F.ahhouse) then return nil end
  local side = UnitFactionGroup("player") or "Alliance"
  local l = {}
  for house, h in pairs(F.ahhouse) do
    if h.ruleset == s.ruleset and h.side == side then
      local r = F.ahprice[house] and F.ahprice[house][item]
      local v = r and (r[5] or r[2])
      if v and v > 0 then l[#l + 1] = v end
    end
  end
  if #l == 0 then return nil end
  table.sort(l)
  return l[math.floor((#l + 1) / 2)]
end

local function Vendor(item)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local sell = select(11, get(item))
  if type(sell) == "number" and sell > 0 then return sell end
  local D = ForeverDB
  local p = D and D.iprice and D.iprice[item]
  return p and p[2] and p[2] > 0 and p[2] or nil
end

local AH = {
  tsm = TSM,
  fp = function(item) return FP_(item) end,
  auctionator = function(item) return Auctionator_(item) end,
  umbral = Umbral,
  fdb = FDB,
}
local AUTO = { "tsm", "fp", "auctionator", "umbral", "fdb" }

-- renvoie le prix (cuivre) et le nom de la source, ou nil
function Prices.Get(item)
  local c = cache[item]
  if c then return c[1], c[2] end
  local s = ns.Settings()
  local ah, src
  if s.price == "auto" then
    for _, k in ipairs(AUTO) do
      ah = AH[k](item, s)
      if ah then src = k; break end
    end
  elseif AH[s.price] then
    ah, src = AH[s.price](item, s), s.price
  end
  local vendor = Vendor(item)
  local net = ah and ah * (1 - s.ahCut)
  local v, from
  if net and (not vendor or net >= vendor) then v, from = net, src
  elseif vendor then v, from = vendor, "vendor" end
  -- un objet pas encore connu du client n'est pas mis en cache : on réessaiera quand il sera chargé
  if v or Prices.Known(item) then cache[item] = { v, from } end
  return v, from
end

-- vrai si le client connaît déjà l'objet (sinon son prix marchand n'est pas encore lisible)
function Prices.Known(item)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  return get(item) ~= nil
end

-- objets du détail encore inconnus du client ; demande leur chargement au serveur
function Prices.Missing(detail)
  local out = {}
  for _, d in ipairs(detail) do
    if not Prices.Known(d.item) then
      out[#out + 1] = d.item
      if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(d.item) end
    end
  end
  return out
end

function Prices.Forget(detail)
  for _, d in ipairs(detail) do cache[d.item] = nil end
end

-- Auctionator : à chaque mise à jour de sa base (scan complet ou recherche à l'hôtel des ventes), on note
-- l'heure et on prévient `changed` (une seule fois, quelques secondes après la dernière mise à jour).
-- regroupe les rafales de mises à jour : `changed` est appelé une fois, 3 s après la dernière
local function Debounced(changed)
  local pending = false
  return function()
    if pending then return end
    pending = true
    local function fire() pending = false; Prices.Reset(); changed() end
    if C_Timer and C_Timer.After then C_Timer.After(3, fire) else fire() end
  end
end

-- Forever Profiteer : il annonce ses nouveaux prix (PRICES_UPDATED) et la fin de tes scans (SCAN_COMPLETE)
-- Date des prix de Forever Profiteer. Pas d'API publique : on cherche dans ses tables (addon et
-- SavedVariables « ForeverProfiteer* ») les nombres qui ressemblent à une date Unix récente.
local STAMP_KEY = { "time", "stamp", "ts", "update", "scan", "generat", "fetch", "refresh", "snapshot", "date", "last", "age" }
local function LooksLikeStampKey(k)
  if type(k) ~= "string" then return false end
  k = k:lower()
  for _, w in ipairs(STAMP_KEY) do if k:find(w, 1, true) then return true end end
  return false
end

-- liste { path, ts, named } triée de la plus récente à la plus ancienne ; parcours borné
function Prices.FPStamps()
  local now = time()
  local lo, hi = 1700000000, now + 86400
  local out, seen, budget = {}, {}, 20000
  local function walk(t, path, depth)
    if seen[t] or depth > 4 then return end
    seen[t] = true
    for k, v in next, t do
      budget = budget - 1
      if budget <= 0 then return end
      local tk, tv = type(k), type(v)
      if tk == "string" or tk == "number" then
        local p = path .. "." .. tostring(k)
        if tv == "number" and v >= lo and v <= hi then
          out[#out + 1] = { path = p, ts = v, named = LooksLikeStampKey(k) }
        elseif tv == "table" and tk == "string" then
          walk(v, p, depth + 1)
        end
      end
    end
  end
  local roots = {}
  for name, v in next, _G do
    if type(name) == "string" and type(v) == "table" and name:find("^ForeverProfiteer") then roots[#roots + 1] = name end
  end
  table.sort(roots)
  for _, name in ipairs(roots) do pcall(walk, _G[name], name, 1) end
  table.sort(out, function(a, b) return a.ts > b.ts end)
  return out
end

local fpDate, fpDateAt
-- date la plus récente portée par un champ au nom de date (gardée 5 min)
function Prices.FPDate()
  if fpDateAt and time() - fpDateAt < 300 then return fpDate end
  fpDate, fpDateAt = nil, time()
  for _, e in ipairs(Prices.FPStamps()) do
    if e.named then fpDate = e.ts; break end
  end
  return fpDate
end

function Prices.HookFP(changed)
  local FP = _G.ForeverProfiteer
  if Prices.fpHooked or type(FP) ~= "table" or type(FP.RegisterMessage) ~= "function" then return false end
  local later = Debounced(changed)
  local function onUpdate() ns.Settings().fpSync = time(); fpDateAt = nil; later() end
  local ok1 = pcall(FP.RegisterMessage, FP, "PRICES_UPDATED", onUpdate)
  local ok2 = pcall(FP.RegisterMessage, FP, "SCAN_COMPLETE", onUpdate)
  Prices.fpHooked = ok1 or ok2
  return Prices.fpHooked
end

function Prices.HookAuctionator(changed)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.RegisterForDBUpdate) or Prices.auctionatorHooked then return false end
  local later = Debounced(changed)
  local ok = pcall(api.RegisterForDBUpdate, "FarmRouteFinder", function()
    ns.Settings().auctionatorSync = time()
    later()
  end)
  Prices.auctionatorHooked = ok
  return ok
end

-- Dates des données de prix, pour l'info-bulle : { { source, ts (secondes) ou nil, days (âge en jours) ou nil } }
-- Auctionator : heure du dernier scan vu par l'addon, sinon l'âge du prix le plus récent parmi les objets lus.
local RULESET_SET = RULESET_UMBRAL
function Prices.SyncInfo()
  local s = ns.Settings()
  local out = {}
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and (s.price == "auto" or s.price == "auctionator") then
    local days
    if not s.auctionatorSync and api.GetAuctionAgeByItemID then
      for item in pairs(cache) do
        local ok, d = pcall(api.GetAuctionAgeByItemID, "FarmRouteFinder", item)
        if ok and type(d) == "number" and (not days or d < days) then days = d end
      end
    end
    out[#out + 1] = { source = "auctionator", ts = s.auctionatorSync, days = days }
  end
  if type(_G.ForeverProfiteer) == "table" and (s.price == "auto" or s.price == "fp") then
    local ts = Prices.FPDate()
    if s.fpSync and (not ts or s.fpSync > ts) then ts = s.fpSync end
    out[#out + 1] = { source = "fp", ts = ts }
  end
  local t = UmbralMarketFallback and UmbralMarketFallback[s.region .. "-" .. (RULESET_SET[s.ruleset] or "pve")]
  if t and (s.price == "auto" or s.price == "umbral") then
    out[#out + 1] = { source = "umbral", ts = type(t.ts) == "number" and t.ts or nil }
  end
  return out
end

-- sources disponibles (pour /frf)
function Prices.Available()
  local s = ns.Settings()
  return {
    tsm = TSM_API ~= nil,
    auctionator = (Auctionator and Auctionator.API) ~= nil,
    fp = type(_G.ForeverProfiteer) == "table",
    umbral = UmbralMarketFallback ~= nil,
    fdb = (ForeverDBFull and ForeverDBFull.ahprice) ~= nil,
    ruleset = s.ruleset,
  }
end
