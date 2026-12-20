-- Tests hors jeu du moteur de route. Usage : lua5.1 tools/test_route.lua
local ns = {}
assert(loadfile("FarmRouteFinder/Route.lua"))("FarmRouteFinder", ns)
local Route = ns.Route
local fails = 0
local function check(cond, msg) if cond then print("ok   " .. msg) else fails = fails + 1; print("FAIL " .. msg) end end

math.randomseed(42)
-- 1) nuage aléatoire : boucle sans croisement, durée >= minLoop
local pts = {}
for i = 1, 150 do pts[i] = { x = math.random() * 3000, y = math.random() * 2000, v = 1000 } end
local r = Route.Solve(pts, { speed = 11.2, handle = 5, minLoop = 360, respawn = 300 })
check(r and #r.points >= 4, "une boucle est trouvée (" .. (r and #r.points or 0) .. " points)")
check(r.time >= 360, string.format("boucle >= 6 min (%.0f s)", r.time))
check(not Route.HasCrossing(r.points), "aucun croisement")
check(not r.short, "pas marquée courte")

-- 2) deux amas : un riche et dense, un pauvre et éloigné -> la boucle reste dans le riche
local two = {}
for i = 1, 60 do two[#two + 1] = { x = 500 + math.random() * 900, y = 500 + math.random() * 900, v = 3000 } end
for i = 1, 60 do two[#two + 1] = { x = 4000 + math.random() * 900, y = 3000 + math.random() * 900, v = 300 } end
local r2 = Route.Solve(two, { speed = 11.2, handle = 5, minLoop = 300, respawn = 0 })
local inRich = 0
for _, p in ipairs(r2.points) do if p.x < 2000 then inRich = inRich + 1 end end
check(inRich == #r2.points, string.format("boucle dans l'amas riche (%d/%d points)", inRich, #r2.points))
check(r2.time >= 300, string.format("durée >= minLoop (%.0f s)", r2.time))

-- 3) trop peu de points : on prend tout et on signale une boucle courte
local few = { { x = 0, y = 0, v = 100 }, { x = 100, y = 0, v = 100 }, { x = 100, y = 100, v = 100 }, { x = 0, y = 100, v = 100 } }
local r3 = Route.Solve(few, { minLoop = 600 })
check(r3.short and #r3.points == 4, "zone trop petite : boucle courte avec tous les points")

-- 4) fusion des points proches
local m = Route.Merge({ { x = 0, y = 0, v = 1 }, { x = 10, y = 0, v = 1 }, { x = 500, y = 0, v = 1 } }, 30)
check(#m == 2 and m[1].v == 2, "fusion des points à moins de 30 yards")

-- 5) le découpage (yield) est appelé
local calls = 0
Route.Solve(pts, { minLoop = 360, yield = function() calls = calls + 1 end })
check(calls > 0, "yield appelé " .. calls .. " fois")

-- 6) estimation rapide : du même ordre que la vraie boucle, et un farm plus dense est mieux classé
local dense, sparse = {}, {}
for i = 1, 60 do
  dense[i] = { x = (i % 10) * 60, y = math.floor(i / 10) * 60, v = 100 }
  sparse[i] = { x = (i % 10) * 250, y = math.floor(i / 10) * 250, v = 100 }
end
local o = { minLoop = 360, respawn = 300 }
local ed, es, rd = Route.Estimate(dense, o), Route.Estimate(sparse, o), Route.Solve(dense, o)
check(ed.rate > es.rate, "estimation : dense > clairsemé")
check(ed.rate > rd.rate * 0.5 and ed.rate < rd.rate * 2, string.format("estimation %.0f proche du calcul %.0f", ed.rate, rd.rate))
check(Route.Estimate(few, { minLoop = 600 }).short, "estimation : zone trop petite")

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
