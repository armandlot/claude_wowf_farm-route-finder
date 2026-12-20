-- Carte du monde : liste déroulante « Farm » et tracé des routes (plusieurs routes superposables).
local _, ns = ...
local MapUI = {}
ns.MapUI = MapUI

local LABEL = { herb = "Herboristerie", ore = "Minage", skin = "Dépeçage", mob = "Mobs ciblés" }
local COLORS = {
  { 1.00, 0.80, 0.20 }, { 0.30, 0.80, 1.00 }, { 1.00, 0.40, 0.40 },
  { 0.50, 1.00, 0.40 }, { 0.90, 0.50, 1.00 }, { 1.00, 1.00, 1.00 },
}

local overlay, dropdown, info
local linePool, dotPool = {}, {}
local usedLines, usedDots = 0, 0

local function MapID() return WorldMapFrame and WorldMapFrame:GetMapID() end

local function IsZoneMap(uiMap)
  local mi = uiMap and C_Map.GetMapInfo(uiMap)
  return mi and mi.mapType == Enum.UIMapType.Zone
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
  MapUI.Refresh()
end

function MapUI.ClearCurrent()
  local id = MapID()
  if id then ns.Settings().routes[id] = {} end
  MapUI.Refresh()
end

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

local function Dot()
  usedDots = usedDots + 1
  local d = dotPool[usedDots]
  if not d then
    d = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    d:SetTexture("Interface\\COMMON\\Indicator-Gray")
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
  if not overlay or not WorldMapFrame:IsShown() then return end
  local id = MapID()
  if not id or not ForeverDB then return end
  local w, h = overlay:GetWidth(), overlay:GetHeight()
  local scale = WorldMapFrame.ScrollContainer.GetCanvasScale and WorldMapFrame.ScrollContainer:GetCanvasScale() or 1
  local thick = 3 / math.max(scale, 0.01)
  for i, key in ipairs(Active(id)) do
    local r = ns.Planner.Result(id, key)
    local c = COLORS[(i - 1) % #COLORS + 1]
    if r then
      -- tous les spawns connus, en petit et pâle
      for _, p in ipairs(r.all) do
        local d = Dot()
        d:SetSize(6 / scale, 6 / scale)
        d:SetVertexColor(c[1], c[2], c[3], 0.35)
        d:SetPoint("CENTER", overlay, "TOPLEFT", p.x * w, -p.y * h)
      end
      -- la boucle
      local pts = r.points
      for k = 1, #pts do
        local a, b = pts[k], pts[k % #pts + 1]
        local l = Line()
        l:SetThickness(thick)
        l:SetColorTexture(c[1], c[2], c[3], 0.9)
        l:SetStartPoint("TOPLEFT", overlay, a.mx * w, -a.my * h)
        l:SetEndPoint("TOPLEFT", overlay, b.mx * w, -b.my * h)
        local d = Dot()
        d:SetSize(11 / scale, 11 / scale)
        d:SetVertexColor(c[1], c[2], c[3], 1)
        d:SetPoint("CENTER", overlay, "TOPLEFT", a.mx * w, -a.my * h)
      end
    end
  end
end

-- texte d'information sous la liste
local function UpdateInfo()
  if not info then return end
  local id = MapID()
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
    if r == nil then txt = "calcul en cours..."
    elseif r == false then txt = "aucun point connu"
    else
      txt = string.format("%d arrêts, %.1f min/boucle, ≈ %s/h%s", #r.points, r.time / 60, ns.Money(r.rate),
        r.short and " (zone trop petite pour la durée mini)" or "")
    end
    lines[#lines + 1] = string.format("|c%s■|r %s : %s", hex, name, txt)
  end
  -- conditions d'Umbral Market : l'attribution est affichée dès que ses prix peuvent servir
  local s = ns.Settings()
  if #lines > 0 and UmbralMarketFallback and (s.price == "auto" or s.price == "umbral") then
    lines[#lines + 1] = "|cff999999Prix de secours : Data by Umbral Market|r"
  end
  info:SetText(table.concat(lines, "\n"))
end

function MapUI.Refresh()
  local id = MapID()
  -- ForeverDB n'est chargé que si cette carte a des routes à afficher (ou à l'ouverture de la liste)
  if id and #Active(id) > 0 and ns.DB() then
    for _, key in ipairs(Active(id)) do
      ns.Planner.Request(id, key, function() Draw(); UpdateInfo() end)
    end
  end
  Draw()
  UpdateInfo()
end

-- détail des gains dans la discussion
function MapUI.PrintDetail()
  local id = MapID()
  if not id then return end
  local umbral = false
  for _, key in ipairs(Active(id)) do
    local r = ns.Planner.Result(id, key)
    if r then
      ns.Print(string.format("%s : %s par visite, boucle de %.0f yards en %.1f min, réapparition %ds", ns.LocalName(r.farm),
        ns.Money(r.perVisit), r.length, r.time / 60, r.opts.respawn))
      for k, d in ipairs(r.detail) do
        if k > 8 then break end
        local _, src = ns.Prices.Get(d.item)
        local name = ((C_Item and C_Item.GetItemNameByID) and C_Item.GetItemNameByID(d.item)) or ("objet " .. d.item)
        print(string.format("   %s : %.1f %% x %.1f à %s (%s)", name, d.chance * 100, d.qty, ns.Money(d.unit), src or "?"))
        if src == "umbral" then umbral = true end
      end
    end
  end
  if umbral then print("   |cff999999Data by Umbral Market (umbralmarket.com/forever)|r") end
end

-- liste déroulante ------------------------------------------------------------------------------------

local function FarmText(id, f)
  local s = ns.LocalName(f) .. " |cff999999(" .. f.count .. ")|r"
  if f.minLv then
    s = s .. string.format(" |cff999999niv %d-%d%s|r", f.minLv, f.maxLv or f.minLv, f.elite and " élite" or "")
  end
  local r = ns.Planner.Result(id, f.key)
  if r then s = s .. "  |cffffcc33≈ " .. ns.Money(r.rate) .. "/h|r" end
  return s
end

local function Generator(_, root)
  local id = MapID()
  root:CreateTitle("Farm Route Finder")
  if not IsZoneMap(id) then
    root:CreateTitle("|cff999999Ouvre la carte d'une zone|r")
    return
  end
  local mi = C_Map.GetMapInfo(id)
  root:CreateTitle("|cffffffff" .. ((mi and mi.name) or "") .. "|r")
  local z = ns.Planner.Zone(id)
  if not z then
    root:CreateTitle("|cffff6666ForeverDB n'est pas installé|r")
    return
  end
  for _, kind in ipairs(ns.Data.KINDS) do
    local list = z.farms[kind]
    local sub = root:CreateButton(string.format("%s (%d)", LABEL[kind], #list))
    if sub.SetScrollMode then sub:SetScrollMode(500) end
    for _, f in ipairs(list) do
      sub:CreateCheckbox(FarmText(id, f),
        function(key) return IsActive(id, key) end,
        function(key) Toggle(id, key) end,
        f.key)
    end
  end
  root:CreateDivider()
  root:CreateButton("Effacer les routes de cette carte", function() MapUI.ClearCurrent() end)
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
    dropdown:SetWidth(150)
    dropdown:SetFrameStrata("HIGH")
    dropdown:SetDefaultText("Farm")
    dropdown:SetupMenu(Generator)
    if dropdown.SetSelectionTranslator then dropdown:SetSelectionTranslator(function() return "Farm" end) end
  else
    ns.Print("l'interface de menus moderne (MenuUtil) est absente : liste déroulante indisponible.")
  end

  info = WorldMapFrame.ScrollContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPRIGHT", WorldMapFrame.ScrollContainer, "TOPRIGHT", -12, -36)
  info:SetJustifyH("RIGHT")
  info:SetShadowOffset(1, -1)

  hooksecurefunc(WorldMapFrame, "OnMapChanged", MapUI.Refresh)
  if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", Draw) end
  WorldMapFrame:HookScript("OnShow", MapUI.Refresh)
end
