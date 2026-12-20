-- Le personnage : son niveau et ses métiers de récolte, pour le filtre « pour moi ».
-- Lecture seule des informations du jeu.
local _, ns = ...
local Player = {}
ns.Player = Player

-- métiers par identifiant de ligne de compétence (API récente) et par nom (API classique, toutes langues)
local SKILL_LINE = { [182] = "herb", [186] = "ore", [393] = "skin" }
local SKILL_NAME = {
  herb = { "Herbalism", "Herboristerie", "Kräuterkunde", "Herboristería", "Erbalismo", "Herborismo", "Травничество" },
  ore = { "Mining", "Minage", "Bergbau", "Minería", "Estrazione", "Mineração", "Горное дело" },
  skin = { "Skinning", "Dépeçage", "Kürschnerei", "Desuello", "Scuoiatura", "Esfolamento", "Снятие шкур" },
}
local BY_NAME = {}
for kind, names in pairs(SKILL_NAME) do
  for _, n in ipairs(names) do BY_NAME[n:lower()] = kind end
end

-- { level, herb = rang ou nil, ore = ..., skin = ... }
function Player.Profile()
  local p = { level = (UnitLevel and UnitLevel("player")) or 60 }
  -- API récente : GetProfessions / GetProfessionInfo (identifiant de ligne de compétence)
  if GetProfessions and GetProfessionInfo then
    for _, idx in pairs({ GetProfessions() }) do
      if idx then
        local _, _, rank, _, _, _, line = GetProfessionInfo(idx)
        local kind = line and SKILL_LINE[line]
        if kind then p[kind] = rank end
      end
    end
  end
  -- API classique : la liste des compétences (fenêtre Compétences), reconnue par le nom
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local name, header, _, rank = GetSkillLineInfo(i)
      local kind = name and not header and BY_NAME[name:lower()]
      if kind and rank then p[kind] = math.max(p[kind] or 0, rank) end
    end
  end
  return p
end

-- la zone où se trouve le joueur (en remontant d'une sous-carte : grotte, ville...), ou nil
function Player.Zone()
  local id = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _ = 1, 5 do
    if not id then return nil end
    local mi = C_Map.GetMapInfo(id)
    if not mi then return nil end
    if mi.mapType == Enum.UIMapType.Zone then return id end
    id = mi.parentMapID
  end
end

-- compétence de dépeçage demandée par un mob (règle du jeu d'origine)
function Player.SkinSkill(level)
  if level <= 10 then return 1 end
  if level <= 20 then return (level - 10) * 10 end
  return level * 5
end

Player.MAX_ABOVE = 2 -- mobs au plus 2 niveaux au-dessus du personnage

-- le personnage peut-il faire ce farm ? Renvoie ok, et la raison sinon ("prof", "skill", "level")
-- ainsi que la valeur demandée.
function Player.Can(f, p)
  p = p or Player.Profile()
  if f.kind == "herb" or f.kind == "ore" then
    if not p[f.kind] then return false, "prof" end
    if (f.skill or 0) > p[f.kind] then return false, "skill", f.skill end
    -- compétence inconnue (nœud propre à Forever) : on s'en tient au niveau de la zone
    if (f.skill or 0) == 0 and f.zoneLv and f.zoneLv > p.level + Player.MAX_ABOVE then
      return false, "level", f.zoneLv
    end
    return true
  end
  if f.minLv and f.minLv > p.level + Player.MAX_ABOVE then return false, "level", f.minLv end
  if f.kind == "skin" then
    if not p.skin then return false, "prof" end
    local need = Player.SkinSkill(f.maxLv or f.minLv or 1)
    if need > p.skin then return false, "skill", need end
  end
  return true
end

-- empreinte du profil : le classement est refait quand elle change (montée de niveau, de compétence)
function Player.Signature(p)
  p = p or Player.Profile()
  return string.format("%d:%s:%s:%s", p.level, tostring(p.herb), tostring(p.ore), tostring(p.skin))
end

return Player
