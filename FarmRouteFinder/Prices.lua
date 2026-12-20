-- Prix des objets (cuivre). Sources, dans l'ordre en mode "auto" :
--   1. TradeSkillMaster  : API publique TSM_API.GetCustomPriceValue (données de l'appli TSM, mises à jour hors jeu)
--   2. Auctionator       : API publique Auctionator.API.v1 (tes propres scans de l'hôtel des ventes)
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
  auctionator = function(item) return Auctionator_(item) end,
  umbral = Umbral,
  fdb = FDB,
}
local AUTO = { "tsm", "auctionator", "umbral", "fdb" }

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
function Prices.HookAuctionator(changed)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.RegisterForDBUpdate) or Prices.auctionatorHooked then return false end
  local pending = false
  local ok = pcall(api.RegisterForDBUpdate, "FarmRouteFinder", function()
    ns.Settings().auctionatorSync = time()
    if pending then return end
    pending = true
    local function fire() pending = false; Prices.Reset(); changed() end
    if C_Timer and C_Timer.After then C_Timer.After(3, fire) else fire() end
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
    umbral = UmbralMarketFallback ~= nil,
    fdb = (ForeverDBFull and ForeverDBFull.ahprice) ~= nil,
    ruleset = s.ruleset,
  }
end
