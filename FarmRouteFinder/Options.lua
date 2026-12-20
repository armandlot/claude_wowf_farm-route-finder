-- Page de réglages (Options du jeu > AddOns > Farm Route Finder) et bouton sur la minicarte.
-- Les mêmes réglages que /frf ; chaque changement relance le calcul des routes et du classement.
local _, ns = ...
local O = {}
ns.Options = O
local L = ns.L

local panel, category, button
local widgets = {}

-- un changement de réglage : on recalcule (une seule fois après une rafale, ex. un curseur qu'on fait glisser)
local pending = false
local function Changed(what)
  if what == "minimap" then ns.MiniMap.Request() end
  if what == "button" then O.UpdateButton() end
  if what == "show" or what == "minimap" or what == "button" then
    if ns.MapUI then ns.MapUI.Refresh() end
    return
  end
  if pending then return end
  pending = true
  local function fire()
    pending = false
    ns.Planner.Invalidate()
    ns.MapUI.Refresh()
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.4, fire) else fire() end
end
O.Changed = Changed

-- contrôles ----------------------------------------------------------------------------------------------

local function Header(parent, text, x, y)
  local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

local function Check(parent, key, label, tip, x, y, what)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  cb:SetSize(26, 26)
  local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  fs:SetText(label)
  cb:SetScript("OnClick", function(self)
    local s = ns.Settings()
    if key == "minimapButton" then s.minimapButton.hide = not self:GetChecked()
    else s[key] = self:GetChecked() and true or false end
    Changed(what or key)
  end)
  if tip then
    cb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:AddLine(tip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  cb.Refresh = function(self)
    local s = ns.Settings()
    if key == "minimapButton" then self:SetChecked(not s.minimapButton.hide) else self:SetChecked(s[key] and true or false) end
  end
  widgets[#widgets + 1] = cb
  return cb
end

-- curseur : valeur affichée avec fmt ; mult convertit la valeur stockée en valeur affichée (ex. 0.5 -> 50 %)
local function Slider(parent, key, label, tip, x, y, min, max, step, fmt)
  local sl = CreateFrame("Slider", nil, parent)
  sl:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 4, y - 18)
  sl:SetSize(220, 16)
  sl:SetOrientation("HORIZONTAL")
  sl:SetMinMaxValues(min, max)
  sl:SetValueStep(step)
  if sl.SetObeyStepsOnDrag then sl:SetObeyStepsOnDrag(true) end
  local track = sl:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT", sl, "LEFT", 0, 0)
  track:SetPoint("RIGHT", sl, "RIGHT", 0, 0)
  track:SetHeight(6)
  track:SetColorTexture(0, 0, 0, 0.6)
  local thumb = sl:CreateTexture(nil, "ARTWORK")
  thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  thumb:SetSize(32, 32)
  sl:SetThumbTexture(thumb)
  local title = sl:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  title:SetPoint("BOTTOMLEFT", sl, "TOPLEFT", 0, 4)
  local function show(v) title:SetText(label .. " : |cffffcc33" .. string.format(fmt, v) .. "|r") end
  local refreshing = false
  sl:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if refreshing then return end
    if ns.Settings()[key] ~= v then
      ns.Settings()[key] = v
      Changed(key)
    end
  end)
  sl:EnableMouseWheel(true)
  sl:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
  if tip then
    sl:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:AddLine(tip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    sl:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  sl.Refresh = function(self)
    refreshing = true
    local v = ns.Settings()[key]
    self:SetValue(v)
    show(v)
    refreshing = false
  end
  widgets[#widgets + 1] = sl
  return sl
end

local PRICE_SOURCES = { "auto", "tsm", "fp", "auctionator", "umbral", "fdb", "vendor" }

local function PriceDropdown(parent, x, y)
  local title = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  title:SetText(L.OPT_PRICE)
  local function label(k) return L["OPT_SRC_" .. k] or k end
  local dd
  if MenuUtil then
    dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dd:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    dd:SetWidth(220)
    dd:SetupMenu(function(_, root)
      for _, k in ipairs(PRICE_SOURCES) do
        root:CreateRadio(label(k), function(v) return ns.Settings().price == v end, function(v)
          ns.Settings().price = v
          Changed("price")
        end, k)
      end
    end)
    dd.Refresh = function(self) if self.GenerateMenu then self:GenerateMenu() end end
  else
    -- sans le système de menus moderne : un bouton qui passe à la source suivante
    dd = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    dd:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    dd:SetSize(220, 22)
    dd:SetScript("OnClick", function(self)
      local s = ns.Settings()
      local i = 1
      for j, k in ipairs(PRICE_SOURCES) do if k == s.price then i = j end end
      s.price = PRICE_SOURCES[i % #PRICE_SOURCES + 1]
      self:Refresh()
      Changed("price")
    end)
    dd.Refresh = function(self) self:SetText(label(ns.Settings().price)) end
  end
  widgets[#widgets + 1] = dd
  return dd
end

local function TsmBox(parent, x, y)
  local title = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  title:SetText(L.OPT_TSM)
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  eb:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 6, -4)
  eb:SetSize(214, 22)
  eb:SetAutoFocus(false)
  local function save(self)
    local v = self:GetText()
    if v ~= "" and v ~= ns.Settings().tsmSource then
      ns.Settings().tsmSource = v
      Changed("tsmSource")
    end
    self:ClearFocus()
  end
  eb:SetScript("OnEnterPressed", save)
  eb:SetScript("OnEditFocusLost", save)
  eb:SetScript("OnEscapePressed", function(self) self:SetText(ns.Settings().tsmSource); self:ClearFocus() end)
  eb.Refresh = function(self) self:SetText(ns.Settings().tsmSource or "") end
  widgets[#widgets + 1] = eb
  return eb
end

local function Button(parent, text, x, y, fn)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  b:SetSize(200, 24)
  b:SetText(text)
  b:SetScript("OnClick", fn)
  return b
end

-- la page --------------------------------------------------------------------------------------------------

function O.Refresh()
  for _, w in ipairs(widgets) do if w.Refresh then w:Refresh() end end
end

local function Build()
  panel = CreateFrame("Frame", "FarmRouteFinderOptions", UIParent)
  panel.name = "Farm Route Finder"
  panel:Hide()
  panel:SetScript("OnShow", O.Refresh)

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
  title:SetText("Farm Route Finder")
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText(L.OPT_SUBTITLE)

  -- colonne de gauche : affichage et prix
  local x, y = 16, -64
  Header(panel, L.OPT_DISPLAY, x, y)
  Check(panel, "show", L.OPT_SHOW, nil, x, y - 22)
  Check(panel, "minimap", L.MINIMAP, nil, x, y - 48)
  Check(panel, "minimapButton", L.OPT_BUTTON, nil, x, y - 74, "button")
  Check(panel, "forMe", L.FOR_ME, L.OPT_FORME_TIP, x, y - 100)
  Check(panel, "mobSkin", L.OPT_MOBSKIN, nil, x, y - 126)

  y = -230
  Header(panel, L.OPT_PRICES, x, y)
  PriceDropdown(panel, x, y - 24)
  TsmBox(panel, x, y - 80)

  y = -360
  Button(panel, L.OPEN_HISTORY, x, y, function() ns.History.Show() end)
  Button(panel, L.OPT_RESET, x, y - 30, function()
    local s = ns.Settings()
    for _, k in ipairs({ "mount", "minLoop", "detour", "gatherTime", "killTime", "occupancy", "stack",
      "mobSkin", "price", "tsmSource", "forMe", "minimap", "show" }) do
      s[k] = ns.DEFAULTS[k]
    end
    O.Refresh()
    Changed("reset")
    ns.MiniMap.Request()
  end)

  -- colonne de droite : calcul des routes
  x, y = 300, -64
  Header(panel, L.OPT_ROUTES, x, y)
  Slider(panel, "mount", L.OPT_MOUNT, L.OPT_MOUNT_TIP, x, y - 24, 0, 200, 10, "%d %%")
  Slider(panel, "minLoop", L.OPT_LOOP, L.OPT_LOOP_TIP, x, y - 68, 3, 20, 1, "%d min")
  Slider(panel, "gatherTime", L.OPT_GATHER, nil, x, y - 112, 1, 20, 1, "%d s")
  Slider(panel, "killTime", L.OPT_KILL, nil, x, y - 156, 5, 90, 1, "%d s")
  Slider(panel, "occupancy", L.OPT_OCC, L.OPT_OCC_TIP, x, y - 200, 0.1, 1, 0.05, "%.2f")
  Slider(panel, "stack", L.OPT_STACK, nil, x, y - 244, 1, 3, 0.1, "%.1f")
  Slider(panel, "detour", L.OPT_DETOUR, L.OPT_DETOUR_TIP, x, y - 288, 1, 2, 0.05, "%.2f")

  -- inscription dans les options du jeu (système récent, sinon l'ancien) ; à défaut, fenêtre à part
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  else
    panel:SetParent(UIParent)
    panel:SetSize(560, 460)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(panel)
    bg:SetColorTexture(0, 0, 0, 0.85)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    if UISpecialFrames then table.insert(UISpecialFrames, "FarmRouteFinderOptions") end
    panel.standalone = true
  end
end

function O.Open()
  if not panel then Build() end
  if category and Settings and Settings.OpenToCategory then
    local id = (category.GetID and category:GetID()) or category.ID
    Settings.OpenToCategory(id)
  elseif not panel.standalone and InterfaceOptionsFrame_OpenToCategory then
    -- l'ancien système demande deux appels la première fois
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  else
    if panel:IsShown() then panel:Hide() else panel:Show() end
  end
end

-- bouton de la minicarte ----------------------------------------------------------------------------------

-- position sur le bord de la minicarte (ronde ou carrée) d'après l'angle enregistré
local function PlaceButton()
  local a = math.rad(ns.Settings().minimapButton.angle or 225)
  local w, h = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
  local x, y = math.cos(a), math.sin(a)
  if GetMinimapShape and GetMinimapShape() == "SQUARE" then
    local d = math.sqrt(2) * (w + 6)
    x = math.max(-(w + 6), math.min(w + 6, x * d))
    y = math.max(-(h + 6), math.min(h + 6, y * d))
  else
    x, y = x * (w + 6), y * (h + 6)
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function O.UpdateButton()
  if panel and panel:IsShown() then O.Refresh() end -- /frf bouton pendant que la page est ouverte
  if not button then return end
  if ns.Settings().minimapButton.hide then button:Hide() else button:Show(); PlaceButton() end
end

local function CreateButton()
  button = CreateFrame("Button", "FarmRouteFinderMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", button, "CENTER", 0, 1)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

  button:SetScript("OnClick", function(_, which)
    if which == "RightButton" then ns.History.Toggle() else O.Open() end
  end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      cx, cy = cx / scale, cy / scale
      ns.Settings().minimapButton.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
      PlaceButton()
    end)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Farm Route Finder", 1, 0.82, 0)
    GameTooltip:AddLine(L.BTN_LEFT, 1, 1, 1)
    GameTooltip:AddLine(L.BTN_RIGHT, 1, 1, 1)
    GameTooltip:AddLine(L.BTN_DRAG, 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  O.UpdateButton()
end

function O.Init()
  local s = ns.Settings()
  s.minimapButton = s.minimapButton or {}
  Build()
  if Minimap then CreateButton() end
end

return O
