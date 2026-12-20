-- Fenêtre « Historique de farm » : tes sessions passées (or/h à l'époque et aux prix actuels) et le
-- classement de tes farms d'après ces sessions.
local _, ns = ...
local H = {}
ns.History = H
local L = ns.L
local S -- ns.Sessions (chargé après)

local ROWS, ROW_H = 16, 20
local frame, rows, headers, footer, tabs
local tab = "sessions"
local offset = 0
local sortKey, sortDesc = "date", true

-- colonnes : clé, titre, largeur, alignement
local COLUMNS = {
  sessions = {
    { "date", "COL_DATE", 110 }, { "zone", "COL_ZONE", 120 }, { "activity", "COL_ACTIVITY", 200 },
    { "duration", "COL_DURATION", 60, "RIGHT" }, { "then", "COL_THEN", 95, "RIGHT" },
    { "now", "COL_NOW", 95, "RIGHT" }, { "diff", "COL_DIFF", 55, "RIGHT" },
  },
  ranking = {
    { "zone", "COL_ZONE", 120 }, { "activity", "COL_ACTIVITY", 230 }, { "count", "COL_SESSIONS", 60, "RIGHT" },
    { "duration", "COL_DURATION", 70, "RIGHT" }, { "then", "COL_BEST", 105, "RIGHT" },
    { "now", "COL_AVG_NOW", 135, "RIGHT" },
  },
}

local function Diff(a, b)
  if not a or a <= 0 then return "" end
  local d = (b - a) / a * 100
  local c = d >= 0.5 and "|cff55ff55+" or (d <= -0.5 and "|cffff5555" or "|cffaaaaaa")
  return string.format("%s%.0f %%|r", c, d)
end

-- lignes des deux onglets (données pures : aussi utilisées par les tests)
function H.SessionRows()
  local out = {}
  for i, s in ipairs(ns.Settings().sessions or {}) do
    local now = S.Rate(s, "now")
    out[#out + 1] = {
      index = i, date = s.start, zone = S.ZoneName(s.uiMap), activity = S.Activity(s),
      duration = s.stop - s.start, ["then"] = s.rate or S.Rate(s, "then"), now = now,
      diff = (s.rate and s.rate > 0) and (now - s.rate) / s.rate or 0,
    }
  end
  return out
end

-- un farm = même zone, même activité, même cible ; trié par or/h moyen aux prix actuels
function H.RankingRows()
  local groups, out = {}, {}
  for _, s in ipairs(ns.Settings().sessions or {}) do
    local k = s.uiMap .. "|" .. tostring(s.mainKind) .. "|" .. tostring(s.mainKey)
    local g = groups[k]
    if not g then
      g = { zone = S.ZoneName(s.uiMap), activity = S.Activity(s), count = 0, duration = 0, ["then"] = 0, value = 0 }
      groups[k] = g
      out[#out + 1] = g
    end
    local d = s.stop - s.start
    g.count = g.count + 1
    g.duration = g.duration + d
    g["then"] = math.max(g["then"], s.rate or 0)
    g.value = g.value + S.Value(s, "now")
  end
  for _, g in ipairs(out) do g.now = g.duration > 0 and g.value / g.duration * 3600 or 0 end
  return out
end

local function Sorted()
  local list = tab == "sessions" and H.SessionRows() or H.RankingRows()
  local key = sortKey
  if tab == "ranking" and key == "date" then key = "now" end
  table.sort(list, function(a, b)
    local x, y = a[key], b[key]
    if x == y then return false end
    if sortDesc then return x > y end
    return x < y
  end)
  return list
end

local function Cell(r, key)
  local v = r[key]
  if key == "date" then return date(L.DATE_FMT, v) end
  if key == "duration" then return S.Duration(v) end
  if key == "then" or key == "now" then return ns.Money(v) end
  if key == "diff" then return Diff(r["then"], r.now) end
  return tostring(v or "")
end

function H.Update()
  if not frame or not frame:IsShown() then return end
  local cols = COLUMNS[tab]
  -- en-têtes
  local x = 12
  for i, h in ipairs(headers) do
    local c = cols[i]
    if c then
      h:Show()
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -58)
      h:SetSize(c[3], 18)
      h.key = c[1]
      local arrow = (sortKey == c[1]) and (sortDesc and " ▼" or " ▲") or ""
      h.text:SetText(L[c[2]] .. arrow)
      h.text:SetJustifyH(c[4] or "LEFT")
      x = x + c[3] + 4
    else
      h:Hide()
    end
  end
  -- lignes
  local list = Sorted()
  offset = math.max(0, math.min(offset, #list - ROWS))
  for i, row in ipairs(rows) do
    local r = list[i + offset]
    if r then
      row:Show()
      row.data = r
      local cx = 0
      for j, fs in ipairs(row.cells) do
        local c = cols[j]
        if c then
          fs:Show()
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", row, "LEFT", cx, 0)
          fs:SetWidth(c[3])
          fs:SetJustifyH(c[4] or "LEFT")
          fs:SetText(Cell(r, c[1]))
          cx = cx + c[3] + 4
        else
          fs:Hide()
        end
      end
    else
      row:Hide()
      row.data = nil
    end
  end
  -- bas de la fenêtre : session en cours, aide
  local cur = S.Current()
  local lines = {}
  if cur then
    local d = cur.last - cur.start
    lines[1] = string.format(L.CURRENT, S.ZoneName(cur.uiMap), S.Duration(d), cur.loots,
      d > 0 and ns.Money(S.Value(cur, "then") / d * 3600) or "?")
  else
    lines[1] = L.NO_CURRENT
  end
  if #list == 0 then lines[#lines + 1] = L.HISTORY_EMPTY
  elseif tab == "sessions" then lines[#lines + 1] = L.HINT_DELETE end
  footer:SetText(table.concat(lines, "\n"))
  for k, b in pairs(tabs) do
    if b.SetEnabled then b:SetEnabled(k ~= tab) end
  end
end

local function SetTab(t)
  tab, offset = t, 0
  sortKey, sortDesc = t == "sessions" and "date" or "now", true
  H.Update()
end

local function DeleteRow(r)
  if not r or not r.index then return end
  local function del()
    table.remove(ns.Settings().sessions, r.index)
    H.Update()
  end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs.FARMROUTEFINDER_DELETE = {
      text = L.DELETE_CONFIRM, button1 = YES or L.YES, button2 = NO or L.NO,
      OnAccept = del, timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("FARMROUTEFINDER_DELETE")
  else
    del()
  end
end

local function Create()
  frame = CreateFrame("Frame", "FarmRouteFinderHistory", UIParent, "BasicFrameTemplateWithInset")
  frame:SetSize(800, 470)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetScript("OnShow", function() H.Update() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "FarmRouteFinderHistory") end
  -- titre du modèle de fenêtre (son emplacement varie selon les versions), sinon le nôtre
  local title = (type(frame.TitleText) == "table" and frame.TitleText)
    or (type(frame.TitleContainer) == "table" and type(frame.TitleContainer.TitleText) == "table" and frame.TitleContainer.TitleText)
  if not title then
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", frame, "TOP", 0, -5)
  end
  title:SetText("Farm Route Finder — " .. L.HISTORY)

  tabs = {}
  local prev
  for _, t in ipairs({ "sessions", "ranking" }) do
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(120, 22)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -30) end
    b:SetText(L[t == "sessions" and "TAB_SESSIONS" or "TAB_RANKING"])
    b:SetScript("OnClick", function() SetTab(t) end)
    tabs[t] = b
    prev = b
  end

  headers = {}
  for i = 1, 7 do
    local h = CreateFrame("Button", nil, frame)
    h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h.text:SetAllPoints(h)
    h:SetScript("OnClick", function(self)
      if sortKey == self.key then sortDesc = not sortDesc else sortKey, sortDesc = self.key, true end
      H.Update()
    end)
    headers[i] = h
  end

  rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(770, ROW_H)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -78 - (i - 1) * ROW_H)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(1, 0.82, 0, 0.12)
    row.cells = {}
    for j = 1, 7 do
      local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetWordWrap(false)
      row.cells[j] = fs
    end
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(self, button)
      if tab == "sessions" and button == "RightButton" then DeleteRow(self.data) end
    end)
    rows[i] = row
  end

  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, offset - delta * 3)
    H.Update()
  end)

  footer = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
  footer:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  footer:SetJustifyH("LEFT")
end

function H.Show()
  S = S or ns.Sessions
  if not frame then Create() end
  frame:Show()
  H.Update()
end

function H.Toggle()
  if frame and frame:IsShown() then frame:Hide() else H.Show() end
end

function H.Init()
  S = ns.Sessions
  S.onChange = function() H.Update() end
end

return H
