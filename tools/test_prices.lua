-- Tests des sources de prix (ordre en mode auto, Forever Profiteer simulé), sans le jeu.
-- Usage : lua5.1 tools/test_prices.lua
local fails = 0
local function check(ok, msg) print((ok and "ok   " or "FAIL ") .. msg); if not ok then fails = fails + 1 end end

_G.UnitFactionGroup = function() return "Horde" end
_G.time = function() return 1000 end
_G.C_Timer = { After = function(_, fn) fn() end }
_G.C_Item = { GetItemInfo = function(id) return "item" .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, 10 end }
local settings = { price = "auto", ahCut = 0.05, tsmSource = "DBMarket", region = "eu", ruleset = "Normal" }
local ns = { Settings = function() return settings end }
assert(loadfile("FarmRouteFinder/Prices.lua"))("FarmRouteFinder", ns)
local P = ns.Prices
local function get(item) P.Reset(); return P.Get(item) end

-- Forever Profiteer simulé : Prices.Sell (prix unitaire avant commission), messages
local messages = {}
_G.ForeverProfiteer = {
  Prices = { Sell = function(id) if id == 1 then return 1000 end end, AtBlackwaterAH = function() return false end },
  Analyzer = { SaleAt = function(id) if id == 2 then return { listEach = 500, ah = 475 } end end },
  RegisterMessage = function(self, msg, fn) messages[msg] = fn end,
}
_G.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 2000 end } } }

local v, src = get(1)
check(src == "fp" and v == 950, "auto : Forever Profiteer avant Auctionator, commission déduite (" .. tostring(v) .. ")")
v, src = get(2)
check(src == "fp" and v == 475, "Forever Profiteer : repli sur Analyzer.SaleAt (" .. tostring(v) .. ")")
v, src = get(3)
check(src == "auctionator", "objet inconnu de Forever Profiteer : Auctionator prend le relais")

_G.TSM_API = { GetCustomPriceValue = function() return 3000 end }
v, src = get(1)
check(src == "tsm", "TSM reste la première source")
_G.TSM_API = nil

settings.price = "fp"
v, src = get(1)
check(src == "fp", "source forcée : /frf prix fp")
settings.price = "auto"

-- un Forever Profiteer qui change ou plante ne casse rien
_G.ForeverProfiteer.Prices.Sell = function() error("boum") end
_G.ForeverProfiteer.Analyzer = nil
v, src = get(1)
check(src == "auctionator", "Forever Profiteer en erreur : source suivante, sans erreur Lua")

-- nouveaux prix annoncés : date notée, recalcul demandé
local changed = 0
check(P.HookFP(function() changed = changed + 1 end), "abonnement aux messages de Forever Profiteer")
messages.PRICES_UPDATED()
check(changed == 1 and settings.fpSync == 1000, "PRICES_UPDATED : date notée et recalcul")
local hasFP = false
for _, e in ipairs(P.SyncInfo()) do if e.source == "fp" and e.ts == 1000 then hasFP = true end end
check(hasFP, "date des prix Forever Profiteer dans l'info-bulle")
check(P.Available().fp, "Forever Profiteer listé dans les sources disponibles")

-- date lue dans les données de Forever Profiteer (SavedVariables), sans événement pendant la session
_G.time = function() return 1800000000 end
_G.ForeverProfiteerDB = { global = { prices = { [2447] = 1750000000 }, meta = { lastUpdate = 1799990000 } } }
local fpts
for _, e in ipairs(P.SyncInfo()) do if e.source == "fp" then fpts = e.ts end end
check(fpts == 1799990000, "date FP lue dans ses données (champ lastUpdate)")
local st = P.FPStamps()
check(#st == 2 and st[1].named and not st[2].named, "/frf fpinfo : dates trouvées, seul le champ nommé est utilisé")
_G.ForeverProfiteerDB = nil
_G.time = function() return 1000 end
_G.ForeverProfiteer = nil
P.fpHooked = nil
check(not P.HookFP(function() end), "sans Forever Profiteer : rien à faire")
v, src = get(1)
check(src == "auctionator", "sans Forever Profiteer : Auctionator")

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
