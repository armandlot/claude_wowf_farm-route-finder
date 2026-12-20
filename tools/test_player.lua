-- Tests du profil du personnage (filtre « pour moi ») avec l'API du jeu simulée.
-- Usage : lua5.1 tools/test_player.lua
local fails = 0
local function check(ok, msg) print((ok and "ok   " or "FAIL ") .. msg); if not ok then fails = fails + 1 end end
local ns = {}
_G.UnitLevel = function() return 32 end

-- API classique : liste des compétences, noms localisés
local lines = { { "Métiers", true }, { "Herboristerie", false, 150 }, { "Dépeçage", false, 120 }, { "Secourisme", false, 200 } }
_G.GetNumSkillLines = function() return #lines end
_G.GetSkillLineInfo = function(i) local l = lines[i]; return l[1], l[2], true, l[3] end
assert(loadfile("FarmRouteFinder/Player.lua"))("FarmRouteFinder", ns)
local P = ns.Player
local p = P.Profile()
check(p.level == 32 and p.herb == 150 and p.skin == 120 and not p.ore, "profil par la liste des compétences (fr)")

-- API récente : GetProfessions / GetProfessionInfo (identifiants 182, 186, 393)
_G.GetNumSkillLines, _G.GetSkillLineInfo = nil, nil
_G.GetProfessions = function() return 1, 2, nil, nil, nil end
_G.GetProfessionInfo = function(i) if i == 1 then return "Mining", nil, 75, 150, 0, 0, 186 end return "Skinning", nil, 60, 75, 0, 0, 393 end
p = P.Profile()
check(p.ore == 75 and p.skin == 60 and not p.herb, "profil par GetProfessions")

-- règles
check(P.SkinSkill(8) == 1 and P.SkinSkill(15) == 50 and P.SkinSkill(30) == 150, "compétence de dépeçage demandée")
local me = { level = 32, herb = 150, skin = 120 }
check(P.Can({ kind = "herb", skill = 125 }, me), "herbe à 125 avec 150")
check(select(2, P.Can({ kind = "herb", skill = 160 }, me)) == "skill", "herbe à 160 refusée")
check(select(2, P.Can({ kind = "ore", skill = 1 }, me)) == "prof", "minage non appris")
check(select(2, P.Can({ kind = "herb", zoneLv = 55 }, me)) == "level", "herbe sans compétence connue, zone niv 55 refusée")
check(P.Can({ kind = "herb", zoneLv = 30 }, me), "herbe sans compétence connue, zone niv 30 acceptée")
check(P.Can({ kind = "skin", minLv = 22, maxLv = 24 }, me), "dépeçage niv 24 (120) avec 120")
check(select(2, P.Can({ kind = "skin", minLv = 25, maxLv = 26 }, me)) == "skill", "dépeçage niv 26 refusé")
check(P.Can({ kind = "mob", minLv = 34, maxLv = 35 }, me), "mob 2 niveaux au-dessus accepté")
check(select(2, P.Can({ kind = "mob", minLv = 35, maxLv = 36 }, me)) == "level", "mob 3 niveaux au-dessus refusé")
check(P.Signature(me) ~= P.Signature({ level = 33, herb = 150, skin = 120 }), "l'empreinte change avec le niveau")

print(fails == 0 and "TOUS LES TESTS PASSENT" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
