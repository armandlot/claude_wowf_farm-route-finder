-- Carte du monde : liste déroulante « Farm » et tracé des routes (plusieurs routes superposables).
local _, ns = ...
local MapUI = {}
ns.MapUI = MapUI

local L = ns.L
local COLORS = {
  { 1.00, 0.80, 0.20 }, { 0.30, 0.80, 1.00 }, { 1.00, 0.40, 0.40 },
  { 0.50, 1.00, 0.40 }, { 0.90, 0.50, 1.00 }, { 1.00, 1.00, 1.00 },
}
MapUI.COLORS = COLORS

local overlay, dropdown, info
local linePool, dotPool = {}, {}
local usedLines, usedDots = 0, 0

local function MapID() return WorldMapFrame and WorldMapFrame:GetMapID() end

local function IsZoneMap(uiMap)
  local mi = uiMap and C_Map.GetMapInfo(uiMap)
  return mi and mi.mapType == Enum.UIMapType.Zone
end

-- OpenMap (carte du monde assemblée) : son API publique, si elle est là
local function OM()
  local o = OpenMapAPI
  if type(o) == "table" and o.major == 1 then return o end
end
local function Stitched()
  local o = OM()
  return o and o.IsStitched() and true or false
end

-- la région dont on parle : sur la carte assemblée d'OpenMap, celle au centre de la vue ;
-- sinon la carte affichée
local function ZoneID()
  local o = OM()
  if o and o.IsStitched() and o.GetView and o.MapAt then
    local u, v = o.GetView()
    local z = u and o.MapAt(u, v)
    if z and IsZoneMap(z) then return z end
  end
  return MapID()
end
MapUI.ZoneID = ZoneID

-- la zone où se trouve le joueur (en remontant d'une sous-carte : grotte, ville...)
local function PlayerZone() return ns.Player.Zone() end

-- la zone de la liste : celle affichée sur la carte, sinon celle du joueur
local function MenuZone()
  local id = ZoneID()
  if IsZoneMap(id) then return id end
  return PlayerZone()
end

local function ZoneName(id)
  local mi = id and C_Map.GetMapInfo(id)
  if mi and mi.name and mi.name ~= "" then return mi.name end
  local u = ForeverDB and ForeverDB.umap and ForeverDB.umap[id]
  return (u and u[1]) or tostring(id)
end

-- affiche une zone : la carte de Blizzard change de carte, celle d'OpenMap glisse jusqu'à la zone
local function GoTo(uiMap)
  if not uiMap then return end
  local o = OM()
  if o and o.IsStitched() and o.version >= 1 and o.ShowWorld and o.WorldFromMap then
    local u, v = o.WorldFromMap(uiMap, 0.5, 0.5)
    if u and o.ShowWorld(u, v) then MapUI.Refresh(); return end
  end
  if WorldMapFrame:GetMapID() ~= uiMap then WorldMapFrame:SetMapID(uiMap) end
  MapUI.Refresh()
end
MapUI.GoTo = GoTo

-- position sur le canevas de la carte (0-1, éventuellement hors champ) d'un point (0-1) de la carte uiMap
local function Place(uiMap, x, y)
  local o = OM()
  if o and o.IsStitched() then
    local u, v = o.WorldFromMap(uiMap, x, y)
    if u then return o.MapFromWorld(MapID(), u, v) end
    return nil
  end
  if uiMap == MapID() then return x, y end
end

-- les cartes dont on dessine les routes : toutes celles qui en ont avec OpenMap (la vue montre les voisines)
local function MapsToDraw()
  if not Stitched() then return { MapID() } end
  local out = {}
  for uiMap, keys in pairs(ns.Settings().routes) do
    if #keys > 0 then out[#out + 1] = uiMap end
  end
  return out
end

local function Active(uiMap)
  local r = ns.Settings().routes
  r[uiMap] = r[uiMap] or {}
  return r[uiMap]
end

local function IsActive(uiMap, key)
  for _, k in ipairs(Active(uiMap)) do if k == key then return true end end
  return false
end

local function Toggle(uiMap, key)
  local l = Active(uiMap)
  for i, k in ipairs(l) do
    if k == key then table.remove(l, i); MapUI.Refresh(); return end
  end
  l[#l + 1] = key
  -- une route choisie pour une autre zone que celle affichée : on y va
  if uiMap ~= ZoneID() then GoTo(uiMap) else MapUI.Refresh() end
end

-- active une route (sans l'enlever si elle l'est déjà) et montre sa zone
local function Activate(uiMap, key)
  if not IsActive(uiMap, key) then local l = Active(uiMap); l[#l + 1] = key end
  GoTo(uiMap)
end

function MapUI.ClearCurrent()
  local id = MenuZone()
  if id then ns.Settings().routes[id] = {} end
  MapUI.Refresh()
end

-- « 20/12/2026 14:32 (il y a 2 h) »
local function When(ts, days)
  if ts then
    local ago = math.max(0, time() - ts)
    local rel
    if ago < 3600 then rel = string.format(L.AGO_MIN, math.max(1, math.floor(ago / 60)))
    elseif ago < 86400 then rel = string.format(L.AGO_H, math.floor(ago / 3600))
    else rel = string.format(L.AGO_D, math.floor(ago / 86400)) end
    return date(L.DATE_FMT, ts) .. " (" .. rel .. ")"
  end
  if days then return days == 0 and L.TODAY or string.format(L.AGO_D, days) end
  return nil
end

-- dates des prix utilisés, en bas des info-bulles
local function AddSyncLines(tt)
  local info = ns.Prices.SyncInfo()
  if #info == 0 then return end
  tt:AddLine(" ")
  tt:AddLine(L.SYNC_TITLE, 0.4, 0.8, 1)
  for _, e in ipairs(info) do
    local w = When(e.ts, e.days)
    if e.source == "auctionator" then
      tt:AddLine(string.format(L.SYNC_AUCTIONATOR, w or L.SYNC_NEVER), 0.8, 0.8, 0.8)
    elseif e.source == "fp" then
      tt:AddLine(string.format(L.SYNC_FP, w or L.SYNC_FP_LOADED), 0.8, 0.8, 0.8)
    else
      tt:AddLine(string.format(L.SYNC_UMBRAL, w or "?"), 0.8, 0.8, 0.8)
    end
  end
end
MapUI.AddSyncLines = AddSyncLines

-- le classement est prêt : l'info-bulle ouverte est remise à jour
-- dessin ---------------------------------------------------------------------------------------------

local function Line()
  usedLines = usedLines + 1
  local l = linePool[usedLines]
  if not l then
    l = overlay:CreateLine(nil, "OVERLAY")
    l:SetTexture("Interface\\Buttons\\WHITE8X8")
    linePool[usedLines] = l
  end
  l:Show()
  return l
end

-- info-bulle d'un point : ce qu'on doit trouver là, ce que ça rapporte, le butin possible
local function ShowTip(self)
  local t = self.tip
  if not t or not GameTooltip then return end
  local f, r, c = t.farm, t.r, t.color
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(L["KIND_" .. f.kind], c[1], c[2], c[3])
  local name = ns.LocalName(f)
  if f.minLv then name = name .. " (" .. string.format(L.LEVEL, f.minLv, f.maxLv or f.minLv) .. (f.elite and L.ELITE or "") .. ")" end
  local fmt = (f.kind == "herb" or f.kind == "ore") and L.TT_GATHER or (f.kind == "skin" and L.TT_SKIN or L.TT_KILL)
  GameTooltip:AddLine(string.format(fmt, name), 1, 1, 1)
  if t.stop then
    GameTooltip:AddLine(string.format(L.TT_STOP, t.stop, t.total), 0.8, 0.8, 0.8)
    if (t.n or 1) > 1 then GameTooltip:AddLine(string.format(L.TT_MERGED, t.n), 0.8, 0.8, 0.8) end
  else
    GameTooltip:AddLine(L.TT_SPAWN, 0.6, 0.6, 0.6)
  end
  GameTooltip:AddLine(string.format(L.TT_VALUE, ns.Money(r.perVisit * (t.n or 1))), 1, 0.82, 0)
  local shown = 0
  for _, d in ipairs(r.detail or {}) do
    if shown >= 6 then break end
    if d.chance >= 0.01 then
      if shown == 0 then GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TT_LOOT) end
      local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(d.item)
      local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
      local left = string.format("%s (%.0f%%)", ns.ItemName(d.item), d.chance * 100)
      GameTooltip:AddDoubleLine(left, ns.Money(d.unit), qc and qc.r or 1, qc and qc.g or 1, qc and qc.b or 1, 1, 1, 1)
      shown = shown + 1
    end
  end
  if shown > 0 then AddSyncLines(GameTooltip) end
  GameTooltip:Show()
end

local function HideTip() if GameTooltip then GameTooltip:Hide() end end

-- un point de la carte : un petit cadre (pour le survol de la souris) avec sa pastille
local function Dot()
  usedDots = usedDots + 1
  local d = dotPool[usedDots]
  if not d then
    d = CreateFrame("Frame", nil, overlay)
    d.tex = d:CreateTexture(nil, "OVERLAY", nil, 2)
    d.tex:SetAllPoints(d)
    d.tex:SetTexture("Interface\\COMMON\\Indicator-Gray")
    -- seul le survol est capté : les clics passent à la carte
    if d.SetMouseMotionEnabled then d:SetMouseMotionEnabled(true) else d:EnableMouse(true) end
    if d.SetMouseClickEnabled then d:SetMouseClickEnabled(false) end
    d:SetScript("OnEnter", ShowTip)
    d:SetScript("OnLeave", HideTip)
    dotPool[usedDots] = d
  end
  d:Show()
  return d
end

local function ClearDrawing()
  for i = 1, usedLines do linePool[i]:Hide() end
  for i = 1, usedDots do dotPool[i]:Hide() end
  usedLines, usedDots = 0, 0
end

local function Draw()
  ClearDrawing()
  if not overlay or not WorldMapFrame:IsShown() or not ns.Settings().show then return end
  if not MapID() or not ForeverDB then return end
  -- au-dessus de l'image de la carte assemblée d'OpenMap
  local o = OM()
  local top = o and o.version >= 2 and o.ArtTopLevel and o.ArtTopLevel()
  if top and overlay:GetFrameLevel() <= top then overlay:SetFrameLevel(top + 5) end
  local w, h = overlay:GetWidth(), overlay:GetHeight()
  -- épaisseur constante à l'écran, quel que soit le zoom (celui de Blizzard ou celui d'OpenMap)
  local scale = overlay:GetEffectiveScale() / math.max(UIParent:GetEffectiveScale(), 0.01)
  scale = math.max(scale, 0.01)
  local thick = 3 / scale
  for _, id in ipairs(MapsToDraw()) do
    for i, key in ipairs(Active(id)) do
      local r = ns.Planner.Result(id, key)
      local c = COLORS[(i - 1) % #COLORS + 1]
      if r then
        -- tous les spawns connus, en petit et pâle
        for _, p in ipairs(r.all) do
          local x, y = Place(id, p.x, p.y)
          if x then
            local d = Dot()
            d:SetSize(7 / scale, 7 / scale)
            d.tex:SetVertexColor(c[1], c[2], c[3], 0.35)
            d:ClearAllPoints()
            d:SetPoint("CENTER", overlay, "TOPLEFT", x * w, -y * h)
            d.tip = { farm = r.farm, r = r, color = c }
          end
        end
        -- la boucle
        local pts, pos = r.points, {}
        for k, p in ipairs(pts) do
          local x, y = Place(id, p.mx, p.my)
          pos[k] = x and { x * w, -y * h } or false
        end
        for k = 1, #pts do
          local a, b = pos[k], pos[k % #pts + 1]
          if a and b then
            local l = Line()
            l:SetThickness(thick)
            l:SetColorTexture(c[1], c[2], c[3], 0.9)
            l:SetStartPoint("TOPLEFT", overlay, a[1], a[2])
            l:SetEndPoint("TOPLEFT", overlay, b[1], b[2])
          end
          if a then
            local d = Dot()
            d:SetSize(12 / scale, 12 / scale)
            d.tex:SetVertexColor(c[1], c[2], c[3], 1)
            d:ClearAllPoints()
            d:SetPoint("CENTER", overlay, "TOPLEFT", a[1], a[2])
            d:SetFrameLevel(overlay:GetFrameLevel() + 2) -- les arrêts de la boucle passent devant les spawns
            d.tip = { farm = r.farm, r = r, color = c, stop = k, total = #pts, n = pts[k].n }
          end
        end
      end
    end
  end
end

-- texte d'information sous la liste
local function UpdateInfo()
  if not info then return end
  local id = ZoneID()
  if not id or not IsZoneMap(id) then info:SetText(""); return end
  local lines = {}
  local z = ForeverDB and ns.Planner.Zone(id)
  for i, key in ipairs(Active(id)) do
    local c = COLORS[(i - 1) % #COLORS + 1]
    local hex = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
    local f = z and ns.Planner.FindFarm(z, key)
    local name = f and ns.LocalName(f) or key
    local r = ns.Planner.Result(id, key)
    local txt
    if r == nil then txt = L.COMPUTING
    elseif r == false then txt = L.NO_POINTS
    else
      txt = string.format(L.SUMMARY, #r.points, r.time / 60, ns.Money(r.rate)) .. (r.short and L.TOO_SMALL or "")
    end
    lines[#lines + 1] = string.format("|c%s■|r %s — %s", hex, name, txt)
  end
  -- conditions d'Umbral Market : l'attribution est affichée dès que ses prix peuvent servir
  local s = ns.Settings()
  if #lines > 0 and UmbralMarketFallback and (s.price == "auto" or s.price == "umbral") then
    lines[#lines + 1] = "|cff999999" .. L.UMBRAL .. "|r"
  end
  info:SetText(table.concat(lines, "\n"))
end

local function UpdateDropdownText()
  if not dropdown then return end
  local id = MenuZone()
  local text = id and string.format(L.DROPDOWN_ZONE, ZoneName(id)) or L.DROPDOWN
  MapUI.dropdownText = text
  if dropdown.OverrideText then dropdown:OverrideText(text) else dropdown:SetDefaultText(text) end
end

function MapUI.Refresh()
  UpdateDropdownText()
  -- ForeverDB n'est chargé que si une carte affichée a des routes (ou à l'ouverture de la liste)
  local maps = MapsToDraw()
  local zone = ZoneID()
  if zone and zone ~= maps[1] then maps[#maps + 1] = zone end
  for _, id in ipairs(maps) do
    if id and #Active(id) > 0 and ns.DB() then
      for _, key in ipairs(Active(id)) do
        ns.Planner.Request(id, key, function() Draw(); UpdateInfo() end)
      end
    end
  end
  Draw()
  UpdateInfo()
  local o = OM()
  if o and o.version >= 5 and o.RefreshMenuToggles then pcall(o.RefreshMenuToggles) end
end

-- détail des gains dans la discussion
function MapUI.PrintDetail()
  local id = ZoneID()
  if not id then return end
  local umbral = false
  for _, key in ipairs(Active(id)) do
    local r = ns.Planner.Result(id, key)
    if r then
      ns.Print(string.format(L.DETAIL_HEADER, ns.LocalName(r.farm), ns.Money(r.perVisit), r.length, r.time / 60,
        r.opts.respawn))
      for k, d in ipairs(r.detail) do
        if k > 8 then break end
        local _, src = ns.Prices.Get(d.item)
        print(string.format(L.DETAIL_LINE, ns.ItemName(d.item), d.chance * 100, d.qty, ns.Money(d.unit), src or "?"))
        if src == "umbral" then umbral = true end
      end
    end
  end
  if umbral then print("   |cff999999Data by Umbral Market (umbralmarket.com/forever)|r") end
end

-- liste déroulante ------------------------------------------------------------------------------------

-- ce qui manque au personnage pour un farm (texte rouge), ou nil
local function Missing(f, me)
  local ok, why, need = ns.Player.Can(f, me)
  if ok then return nil end
  if why == "prof" then return L.NOT_LEARNED end
  if why == "skill" then return string.format(L.SKILL, need) end
  return string.format(L.NEED_LEVEL, need)
end

-- « Pour toi : niv 42 · Herboristerie 215 · Dépeçage 180 »
local function ProfileLine()
  local p = ns.Player.Profile()
  local parts = { string.format(L.YOU, p.level) }
  for _, kind in ipairs({ "herb", "ore", "skin" }) do
    if p[kind] then parts[#parts + 1] = L["KIND_" .. kind] .. " " .. p[kind] end
  end
  return table.concat(parts, " · ")
end

local function FarmText(id, f, me)
  local miss = Missing(f, me)
  local s = (miss and "|cff808080" or "") .. ns.LocalName(f) .. (miss and "|r" or "") .. " |cff999999(" .. f.count .. ")|r"
  if f.skill and f.skill > 0 and not miss then s = s .. " |cff999999" .. string.format(L.SKILL, f.skill) .. "|r" end
  if f.minLv then
    s = s .. " |cff999999" .. string.format(L.LEVEL, f.minLv, f.maxLv or f.minLv) .. (f.elite and L.ELITE or "") .. "|r"
  end
  if miss then s = s .. " |cffff5555" .. miss .. "|r" end
  local r = ns.Planner.Result(id, f.key)
  if r then s = s .. "  |cffffcc33≈ " .. ns.Money(r.rate) .. "/h|r" end
  return s
end

-- sous-menu « Zone » : ma zone, puis les zones de chaque continent
local function ZoneMenu(root, current)
  local sub = root:CreateButton(string.format(L.ZONE_MENU, current and ZoneName(current) or "?"))
  local function isSel(id) return id == current end
  local function set(id) GoTo(id) end
  local mine = PlayerZone()
  if mine then sub:CreateRadio(string.format(L.MY_ZONE, ZoneName(mine)), isSel, set, mine) end
  local groups, order = {}, {}
  for _, z in ipairs(ns.Planner.Zones()) do
    local p = (z.parent == 1414 or z.parent == 1415) and z.parent or 0
    if not groups[p] then groups[p] = {}; order[#order + 1] = p end
    table.insert(groups[p], z.id)
  end
  table.sort(order, function(a, b) return (a == 0 and 9999 or a) < (b == 0 and 9999 or b) end)
  for _, p in ipairs(order) do
    local list = groups[p]
    table.sort(list, function(a, b) return ZoneName(a) < ZoneName(b) end)
    local cont = sub:CreateButton(p == 0 and L.OTHER_MAPS or ZoneName(p))
    if cont.SetScrollMode then cont:SetScrollMode(500) end
    for _, id in ipairs(list) do cont:CreateRadio(ZoneName(id), isSel, set, id) end
  end
end

local function BestLine(i, e)
  local f = e.farm
  local extra = ""
  if f.skill and f.skill > 0 then extra = " |cff999999(" .. string.format(L.SKILL, f.skill) .. ")|r"
  elseif f.minLv then extra = " |cff999999(" .. string.format(L.LEVEL, f.minLv, f.maxLv or f.minLv) .. (f.elite and L.ELITE or "") .. ")|r" end
  return string.format("%d. %s — %s%s", i, ZoneName(e.uiMap), ns.LocalName(f), extra), ns.Money(e.rate) .. "/h"
end

-- sous-menu « Meilleures zones » : un clic va dans la zone et trace la route
local function BestMenu(root)
  local list, done, total = ns.Planner.Ranking()
  local sub = root:CreateButton(L.BEST_MENU)
  sub:CreateTitle("|cff999999" .. (ns.Settings().forMe and ProfileLine() or L.ALL_FARMS) .. "|r")
  if not list then
    sub:CreateTitle("|cff999999" .. string.format(L.BEST_COMPUTING, done, total) .. "|r")
    return
  end
  for _, kind in ipairs(ns.Planner.RANK_KINDS) do
    sub:CreateTitle(L["KIND_" .. kind])
    local l = list[kind] or {}
    if #l == 0 then
      sub:CreateTitle("|cff999999" .. ((list.missing and list.missing[kind]) and L.NOT_LEARNED or L.BEST_NONE) .. "|r")
    end
    for i, e in ipairs(l) do
      local left, right = BestLine(i, e)
      sub:CreateButton(left .. "  |cffffcc33≈ " .. right .. "|r", function() Activate(e.uiMap, e.key) end)
    end
  end
end

local function Generator(_, root)
  root:CreateTitle("Farm Route Finder")
  if not ns.DB() then
    root:CreateTitle("|cffff6666" .. L.NO_FDB .. "|r")
    return
  end
  ns.Planner.RequestRanking(MapUI.RankingReady)
  local id = MenuZone()
  ZoneMenu(root, id)
  BestMenu(root)
  root:CreateCheckbox(L.FOR_ME, function() return ns.Settings().forMe end, function()
    local s = ns.Settings()
    s.forMe = not s.forMe
    ns.Planner.Invalidate()
    MapUI.Refresh()
  end)
  root:CreateCheckbox(L.MINIMAP, function() return ns.Settings().minimap end, function()
    local s = ns.Settings()
    s.minimap = not s.minimap
    ns.MiniMap.Request()
  end)
  root:CreateButton(L.OPEN_HISTORY, function() ns.History.Show() end)
  root:CreateButton(L.OPEN_OPTIONS, function() ns.Options.Open() end)
  root:CreateDivider()
  if not IsZoneMap(id) then
    root:CreateTitle("|cff999999" .. L.OPEN_ZONE .. "|r")
    return
  end
  root:CreateTitle("|cffffffff" .. ZoneName(id) .. "|r")
  local z = ns.Planner.Zone(id)
  if not z then
    root:CreateTitle("|cffff6666" .. L.NO_FDB .. "|r")
    return
  end
  local me = ns.Player.Profile()
  for _, kind in ipairs(ns.Data.KINDS) do
    -- triés par nom dans la langue du joueur
    local list = {}
    for i, f in ipairs(z.farms[kind]) do list[i] = f end
    table.sort(list, function(a, b) return ns.LocalName(a) < ns.LocalName(b) end)
    local sub = root:CreateButton(string.format("%s (%d)", L["KIND_" .. kind], #list))
    if sub.SetScrollMode then sub:SetScrollMode(500) end
    for _, f in ipairs(list) do
      sub:CreateCheckbox(FarmText(id, f, me),
        function(key) return IsActive(id, key) end,
        function(key) Toggle(id, key) end,
        f.key)
    end
  end
  root:CreateDivider()
  root:CreateButton(L.CLEAR, function() MapUI.ClearCurrent() end)
end

-- info-bulle de la liste : les meilleures zones du moment (top 3 par métier)
local function ShowBest(owner)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
  GameTooltip:AddLine(L.BEST, 1, 0.82, 0)
  GameTooltip:AddLine(ns.Settings().forMe and ProfileLine() or L.ALL_FARMS, 0.7, 0.7, 0.7)
  if not ns.DB() then
    GameTooltip:AddLine(L.NO_FDB, 1, 0.4, 0.4)
    GameTooltip:Show()
    return
  end
  ns.Planner.RequestRanking(MapUI.RankingReady)
  local list, done, total = ns.Planner.Ranking()
  if not list then
    GameTooltip:AddLine(string.format(L.BEST_COMPUTING, done, total), 0.7, 0.7, 0.7)
  else
    for _, kind in ipairs(ns.Planner.RANK_KINDS) do
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(L["KIND_" .. kind], 0.4, 0.8, 1)
      local l = list[kind] or {}
      if #l == 0 then
        GameTooltip:AddLine((list.missing and list.missing[kind]) and L.NOT_LEARNED or L.BEST_NONE, 0.6, 0.6, 0.6)
      end
      for i, e in ipairs(l) do
        local left, right = BestLine(i, e)
        GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 0.8, 0.2)
      end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.BEST_NOTE, 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(L.BEST_HINT, 0.6, 0.6, 0.6, true)
  end
  AddSyncLines(GameTooltip)
  local s = ns.Settings()
  if UmbralMarketFallback and (s.price == "auto" or s.price == "umbral") then
    GameTooltip:AddLine(L.UMBRAL, 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end
MapUI.ShowBest = ShowBest

-- de nouveaux prix sont arrivés (scan Auctionator) : tout est recalculé, classement compris s'il existait
function MapUI.PricesChanged()
  local had = ns.Planner.Ranking() ~= nil
  ns.Planner.Invalidate()
  MapUI.Refresh()
  if had then ns.Planner.RequestRanking(MapUI.RankingReady) end
  MapUI.RankingReady()
end

function MapUI.RankingReady()
  if dropdown and GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == dropdown
    and GameTooltip:IsShown() then
    ShowBest(dropdown)
  end
end

-- ouvre la liste des farms sous la souris (bouton d'OpenMap, clic droit)
function MapUI.OpenMenu()
  if MenuUtil and MenuUtil.CreateContextMenu then MenuUtil.CreateContextMenu(UIParent, Generator) end
end

-- intégration OpenMap : interrupteur dans son menu (et sur son plateau de boutons), suivi de sa vue
local function HookOpenMap()
  local o = OM()
  if not o or MapUI.openMapHooked then return end
  MapUI.openMapHooked = true
  if o.RegisterMenuToggle then
    pcall(o.RegisterMenuToggle, "FarmRouteFinder", {
      id = "routes",
      label = L.OM_LABEL,
      icon = "Interface\\Icons\\INV_Misc_Map_01",
      section = "Farm Route Finder",
      get = function() return ns.Settings().show end,
      set = function(on) ns.Settings().show = on and true or false; MapUI.Refresh() end,
      onRightClick = MapUI.OpenMenu,
      rightClickTip = L.OM_RIGHT,
    })
  end
  if o.RegisterCallback then
    local redraw = function() Draw(); UpdateInfo() end
    pcall(o.RegisterCallback, MapUI, "OpenMap_ViewChanged", function() MapUI.Refresh() end)
    pcall(o.RegisterCallback, MapUI, "OpenMap_StitchedChanged", redraw)
    pcall(o.RegisterCallback, MapUI, "OpenMap_Showing", redraw)
  end
end

function MapUI.Init()
  if not WorldMapFrame then return end
  local canvas = WorldMapFrame.ScrollContainer.Child
  overlay = CreateFrame("Frame", nil, canvas)
  overlay:SetAllPoints(canvas)
  overlay:SetFrameLevel(canvas:GetFrameLevel() + 50)
  overlay:SetScript("OnSizeChanged", Draw)

  if CreateFrame and MenuUtil then
    dropdown = CreateFrame("DropdownButton", nil, WorldMapFrame.ScrollContainer, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPRIGHT", WorldMapFrame.ScrollContainer, "TOPRIGHT", -80, -6)
    dropdown:SetWidth(200)
    dropdown:SetFrameStrata("HIGH")
    dropdown:SetDefaultText(L.DROPDOWN)
    dropdown:SetupMenu(Generator)
    if dropdown.SetSelectionTranslator then
      dropdown:SetSelectionTranslator(function() return MapUI.dropdownText or L.DROPDOWN end)
    end
    dropdown:HookScript("OnEnter", ShowBest)
    dropdown:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  else
    ns.Print(L.NO_MENU)
  end

  info = WorldMapFrame.ScrollContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPRIGHT", WorldMapFrame.ScrollContainer, "TOPRIGHT", -12, -36)
  info:SetJustifyH("RIGHT")
  info:SetShadowOffset(1, -1)

  HookOpenMap()
  hooksecurefunc(WorldMapFrame, "OnMapChanged", MapUI.Refresh)
  if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", Draw) end
  WorldMapFrame:HookScript("OnShow", MapUI.Refresh)
end
