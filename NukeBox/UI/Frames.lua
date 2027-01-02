local addonName, ns = ...

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UIParent = UIParent

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local WIDTH = 148
local COLUMN_GAP = 3
local ROW_H, ROW_H_COMPACT = 24, 14
local HEADER_H = 16
local HEADER_PAD_X, HEADER_PAD_Y = 4, 2
local SCORE_WIDTH = 46
local RANK_WIDTH = 36
local SCORE_END = WIDTH + (ns.Platform.Supports.ScoreTotals and 2 * SCORE_WIDTH or 0)
local RANK_END = SCORE_END + (ns.Platform.Supports.ScoreRank and RANK_WIDTH or 0)
local HEALER_WIDTH = 22
local CELL_WIDTH = RANK_END + HEALER_WIDTH

ns.panels = {}
ns.pendingLayout = false

local function AddBorder(frame, size, r, g, b, a)
  local t = {}
  for i = 1, 4 do
    local tex = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    tex:SetColorTexture(r, g, b, a or 1)
    t[i] = tex
  end
  t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("TOPRIGHT"); t[1]:SetHeight(size)
  t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); t[2]:SetHeight(size)
  t[3]:SetPoint("TOPLEFT"); t[3]:SetPoint("BOTTOMLEFT"); t[3]:SetWidth(size)
  t[4]:SetPoint("TOPRIGHT"); t[4]:SetPoint("BOTTOMRIGHT"); t[4]:SetWidth(size)
  return t
end
ns.AddBorder = AddBorder

function ns.SetBorderColor(border, r, g, b, a)
  for i = 1, 4 do border[i]:SetColorTexture(r, g, b, a or 1) end
end

function ns.SetBorderShown(border, shown)
  for i = 1, 4 do border[i]:SetShown(shown) end
end

local function ScoreColumn(parent, rightEdge, width, r, g, b, caption)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetWidth(width - 8)
  text:SetJustifyH("RIGHT")
  text:SetWordWrap(false)
  text:SetTextColor(r, g, b)
  local x = rightEdge - 4
  if caption then
    text:SetPoint("TOPRIGHT", parent, "TOPLEFT", x, -HEADER_PAD_Y)
    text:SetText(caption)
  else
    text:SetPoint("RIGHT", parent, "LEFT", x, 0)
  end
  return text
end

local function HealerMarkSlot(row)
  if row.rec.test then return row.rec, "healerMarked" end
  return row.panel.healerMarks, row.rec.key
end

function ns.Row_UpdateHealerMark(row)
  local marks, key = HealerMarkSlot(row)
  if marks[key] then
    row.healerIcon:SetTextColor(0.35, 1, 0.55)
  else
    row.healerIcon:SetTextColor(0.6, 0.6, 0.6)
  end
end

local function ShowHealerTooltip(button, row)
  local rec = row.rec
  if not rec then return end
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  local marks, key = HealerMarkSlot(row)
  if marks[key] then
    GameTooltip:SetText("取消治疗标记")
    if not rec.test then
      local side = row.panel.kind == "enemies" and "enemy" or "ally"
      GameTooltip:AddLine(ns.Markers_IsVisible(side, rec.key) and "头顶标记可见" or "位置未知")
    end
  else
    GameTooltip:SetText("标记为治疗")
  end
  GameTooltip:Show()
end

-- Row: secure button (click target) + non-secure `content` child holding every
-- visual, so data can be shown/cleared in combat without touching the button.
local function CreateRow(panel, index)
  local row = CreateFrame("Button", nil, panel.frame, "SecureActionButtonTemplate")
  row:RegisterForClicks(GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
  row:SetSize(CELL_WIDTH, ROW_H)
  row.index = index
  row.panel = panel

  local c = CreateFrame("Frame", nil, row)
  c:SetAllPoints()
  row.content = c

  local bg = c:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.8)

  local health = CreateFrame("StatusBar", nil, c)
  health:SetStatusBarTexture(BAR_TEXTURE)
  health:SetPoint("TOPLEFT", 1, -1)
  health:SetWidth(WIDTH - 2)
  health:SetHeight(ROW_H - 2)
  health:SetMinMaxValues(0, 1)
  health:SetValue(1)
  local hbg = health:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetTexture(BAR_TEXTURE)
  health.bg = hbg
  row.health = health

  local overlay = CreateFrame("Frame", nil, health)
  overlay:SetAllPoints()
  overlay:SetFrameLevel(health:GetFrameLevel() + 2)

  local icon = overlay:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("LEFT", 2, 0)
  icon:SetSize(ROW_H - 6, ROW_H - 6)
  row.classIcon = icon

  local name = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
  name:SetPoint("RIGHT", -52, 0)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  name:SetMaxLines(1)
  name:SetShadowOffset(1, -1)
  row.nameText = name

  local pct = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pct:SetPoint("RIGHT", -40, 0)
  row.pctText = pct

  local raid = overlay:CreateTexture(nil, "OVERLAY")
  raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  raid:SetPoint("RIGHT", -2, 0)
  raid:SetSize(16, 16)
  raid:Hide()
  row.raidIcon = raid

  local flag = overlay:CreateTexture(nil, "OVERLAY")
  flag:SetTexture("Interface\\WorldStateFrame\\ColumnIcon-FlagCapture2")
  flag:SetPoint("RIGHT", raid, "LEFT", -2, 0)
  flag:SetSize(18, 18)
  flag:Hide()
  row.flagIcon = flag

  if ns.Platform.Supports.ScoreTotals then
    row.damage = ScoreColumn(c, WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42)
    row.healing = ScoreColumn(c, SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67)
  end
  if ns.Platform.Supports.ScoreRank then
    row.rank = ScoreColumn(c, RANK_END, RANK_WIDTH, 0.8, 0.85, 1)
  end

  local healer = CreateFrame("Button", nil, c)
  healer:SetPoint("TOPRIGHT")
  healer:SetPoint("BOTTOMRIGHT")
  healer:SetWidth(HEALER_WIDTH)
  healer:RegisterForClicks("LeftButtonUp")
  healer:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  local healerIcon = healer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  healerIcon:SetPoint("CENTER")
  healerIcon:SetText("+")
  row.healerIcon = healerIcon
  healer:SetScript("OnEnter", function(self) ShowHealerTooltip(self, row) end)
  healer:SetScript("OnLeave", function() GameTooltip:Hide() end)
  healer:SetScript("OnClick", function(self)
    local rec = row.rec
    if not rec then return end
    local marks, key = HealerMarkSlot(row)
    marks[key] = not marks[key] or nil
    ns.Row_UpdateHealerMark(row)
    if not rec.test then ns.Markers_UpdateHealerMarks() end
    ShowHealerTooltip(self, row)
  end)

  row.border = AddBorder(c, 1, 0, 0, 0, 1)
  row.highlight = AddBorder(c, 2, 1, 0.82, 0, 1)
  ns.SetBorderShown(row.highlight, false)

  row:Hide()
  return row
end

local function SavePosition(panel)
  local point, _, relPoint, x, y = panel.frame:GetPoint(1)
  panel.db.point = { point, "UIParent", relPoint, x, y }
end

local function StopPanelDrag(panel)
  if not panel.dragging then return end
  if InCombatLockdown() then
    panel.pendingDragStop = true
    ns.pendingLayout = true
    return
  end
  panel.dragging = nil
  panel.pendingDragStop = nil
  panel.frame:StopMovingOrSizing()
  SavePosition(panel)
end

local function ApplyPresentation(panel)
  local p = panel.db.point
  panel.frame:ClearAllPoints()
  panel.frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
  panel.frame:SetScale(panel.db.scale or 1)
  panel.frame:SetAlpha(panel.db.opacity / 100)
end

local function ShowSortTooltip(button, panel, key, caption)
  GameTooltip:SetOwner(button, "ANCHOR_TOP")
  GameTooltip:SetText("按" .. caption .. "排序")
  if panel.db.sortKey == key then
    if panel.sortPending then
      GameTooltip:AddLine("战斗中，脱战后更新排序。", 1, 0.65, 0.25, true)
    elseif panel.sortLimited then
      GameTooltip:AddLine("部分数值暂时不可读，按本场最近可读数值排序。", 0.8, 0.8, 0.8, true)
    end
    if key ~= "class" and not panel.sortPending then
      GameTooltip:AddLine(string.format("可用于排序：%d/%d 人（含历史值）", panel.sortAvailable or 0, #panel.sourceList), 0.8, 0.8, 0.8)
    end
  end
  GameTooltip:Show()
end

local function SelectSort(panel, key)
  local db = panel.db
  if (db.sortKey or "class") == key then
    db.sortKey = key
    db.sortDescending = not db.sortDescending
  else
    db.sortKey = key
    db.sortDescending = key ~= "class"
  end
  if InCombatLockdown() then ns.Print("战斗中，排序脱战后生效") end
  ns.Panel_SetList(panel, panel.sourceList)
  if key ~= "class" and not ns.testMode and ns.Platform.IsInBattleground() then
    if not InCombatLockdown() and #panel.sourceList > 0 and panel.sortAvailable == 0 then
      ns.Print("当前没有可读的排序数值，已请求更新计分板。")
    end
    ns.Platform.RequestScores()
  end
end

local function SortHeader(panel, key, caption, rightEdge, width, r, g, b, second)
  local button = CreateFrame("Button", nil, panel.header)
  button:SetPoint("TOPRIGHT", panel.header, "TOPLEFT", rightEdge, 0)
  button:SetSize(width, HEADER_H)
  button:RegisterForClicks("LeftButtonUp")
  button:SetScript("OnClick", function() SelectSort(panel, key) end)
  button:SetScript("OnEnter", function(self) ShowSortTooltip(self, panel, key, caption) end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  local text = ScoreColumn(button, width, width, r, g, b, caption)
  text:SetWidth(width - 3)
  text:ClearAllPoints()
  text:SetPoint("TOPRIGHT", -1, -HEADER_PAD_Y)
  panel.sortHeaders[#panel.sortHeaders + 1] = { key = key, caption = caption, text = text }
  if second then
    panel.secondHeaders[#panel.secondHeaders + 1] = button
    button:Hide()
  end
  return button
end

-- kind: "enemies" | "allies"; title: header prefix.
function ns.Panel_Create(kind, title)
  local panel = { title = title, rows = {}, list = {}, sourceList = {}, sortHeaders = {}, secondHeaders = {}, db = NukeBoxDB[kind] }
  panel.kind = kind
  panel.healerMarks = {}
  if panel.db.sortKey == "name" then
    panel.db.sortKey = "class"
    panel.db.sortDescending = false
  end
  local f = CreateFrame("Frame", "NukeBox" .. kind .. "Panel", UIParent)
  f:SetSize(CELL_WIDTH, HEADER_H)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:Hide()
  panel.frame = f

  local header = CreateFrame("Frame", nil, f)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(HEADER_H)
  header:EnableMouse(true)
  header:RegisterForDrag("LeftButton")
  local function StartDrag()
    if NukeBoxDB.locked or InCombatLockdown() then return end
    panel.dragging = true
    f:StartMoving()
  end
  local function StopDrag() StopPanelDrag(panel) end
  header:SetScript("OnDragStart", StartDrag)
  header:SetScript("OnDragStop", StopDrag)
  local hbg = header:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(0, 0, 0, 0.6)
  local text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  text:SetPoint("TOPLEFT", HEADER_PAD_X, -HEADER_PAD_Y)
  text:SetWidth(WIDTH - 2 * HEADER_PAD_X)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(true)
  text:SetNonSpaceWrap(false)
  text:SetMaxLines(1)
  panel.header, panel.headerText = header, text
  local nameButton = CreateFrame("Button", nil, header)
  nameButton:SetPoint("TOPLEFT")
  nameButton:SetPoint("BOTTOMLEFT")
  nameButton:SetWidth(WIDTH)
  nameButton:RegisterForClicks("LeftButtonUp")
  nameButton:RegisterForDrag("LeftButton")
  nameButton:SetScript("OnMouseDown", function(self) self.dragged = false end)
  nameButton:SetScript("OnDragStart", function(self)
    self.dragged = true
    StartDrag()
  end)
  nameButton:SetScript("OnDragStop", StopDrag)
  nameButton:SetScript("OnClick", function(self)
    if not self.dragged then SelectSort(panel, "class") end
  end)
  nameButton:SetScript("OnEnter", function(self) ShowSortTooltip(self, panel, "class", "职业") end)
  nameButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  nameButton:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")

  local secondOffset = CELL_WIDTH + COLUMN_GAP
  SortHeader(panel, "class", "职业", secondOffset + WIDTH, WIDTH, 1, 0.82, 0, true)
  if ns.Platform.Supports.ScoreTotals then
    SortHeader(panel, "damageValue", "伤害", WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42)
    SortHeader(panel, "healingValue", "治疗", SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67)
    SortHeader(panel, "damageValue", "伤害", secondOffset + WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42, true)
    SortHeader(panel, "healingValue", "治疗", secondOffset + SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67, true)
  end
  if ns.Platform.Supports.ScoreRank then
    SortHeader(panel, "rankValue", "军阶", RANK_END, RANK_WIDTH, 0.8, 0.85, 1)
    SortHeader(panel, "rankValue", "军阶", secondOffset + RANK_END, RANK_WIDTH, 0.8, 0.85, 1, true)
  end

  ApplyPresentation(panel)
  ns.panels[kind] = panel
  return panel
end

-- Pre-build rows out of combat so in-combat joins only need data.
function ns.Panel_EnsureRows(panel, n)
  if InCombatLockdown() then ns.pendingLayout = true return end
  for i = #panel.rows + 1, n do panel.rows[i] = CreateRow(panel, i) end
end

local function IsCompact(panel)
  return #panel.list >= (NukeBoxDB.compactAt or 16)
end

local function RowHeight(compact)
  if compact then return ROW_H_COMPACT end
  return ROW_H
end

-- Secure part: positions, visibility, click attributes. Out of combat only.
local function ApplySecure(panel)
  local config = ns.CurrentBattlegroundSettings()
  local twoColumns = config and config.twoColumns == true
  local columns = twoColumns and 2 or 1
  panel.frame:SetWidth(columns * CELL_WIDTH + (columns - 1) * COLUMN_GAP)
  for _, button in ipairs(panel.secondHeaders) do button:SetShown(twoColumns == true) end
  local compact = IsCompact(panel)
  local h = RowHeight(compact)
  local list = panel.list
  for i, row in ipairs(panel.rows) do
    local rec = list[i]
    if rec then
      row:SetHeight(h)
      row:ClearAllPoints()
      local column = (i - 1) % columns
      local line = math.floor((i - 1) / columns)
      row:SetPoint("TOPLEFT", panel.header, "BOTTOMLEFT", column * (CELL_WIDTH + COLUMN_GAP), -1 - line * (h + 1))
      if panel.Configure then panel.Configure(row, rec) end
      row:Show()
    else
      row:Hide()
    end
  end
  panel.frame:SetHeight(panel.header:GetHeight() + math.ceil(#list / columns) * (h + 1))
end

local function ApplyList(panel, list)
  panel.list = list
  local compact = IsCompact(panel)
  for i, row in ipairs(panel.rows) do
    local rec = list[i]
    if row.rec and row.rec.row == row then row.rec.row = nil end
    row.rec = rec
    if rec then
      rec.row = row
      row.content:Show()
      ns.Row_SetCompact(row, compact, RowHeight(compact))
      ns.Row_Refresh(row)
    else
      row.content:Hide()
    end
  end
  ns.Panel_UpdateHeader(panel)
  ApplySecure(panel)
end

function ns.Panel_SetList(panel, list)
  panel.sourceList = list
  if InCombatLockdown() then
    local current = {}
    for _, rec in ipairs(list) do current[rec] = true end
    for _, row in ipairs(panel.rows) do
      if row.rec then row.content:SetShown(current[row.rec] == true) end
    end
    panel.sortPending = true
    ns.Panel_UpdateHeader(panel)
    ns.pendingLayout = true
    return
  end
  local sorted, limited, available = ns.Roster_SortedList(list, panel.db.sortKey or "class", panel.db.sortDescending)
  panel.sortLimited, panel.sortPending, panel.sortAvailable = limited, false, available
  ApplyList(panel, sorted)
end

function ns.Panel_RefreshSort(panel)
  local key = panel.db.sortKey
  if not key or key == "class" then return end
  if InCombatLockdown() then
    panel.sortPending = true
    ns.Panel_UpdateHeader(panel)
    ns.pendingLayout = true
    return
  end
  local sorted, limited, available = ns.Roster_SortedList(panel.sourceList, key, panel.db.sortDescending)
  local stateChanged = panel.sortLimited ~= limited or panel.sortPending
  panel.sortLimited, panel.sortPending, panel.sortAvailable = limited, false, available
  if #sorted == #panel.list then
    local changed = false
    for i, rec in ipairs(sorted) do
      if rec ~= panel.list[i] then changed = true; break end
    end
    if not changed then
      if stateChanged then ns.Panel_UpdateHeader(panel) end
      return
    end
  end
  ApplyList(panel, sorted)
end

function ns.Panel_UpdateHeader(panel)
  local text = panel.headerText
  local inCombat = InCombatLockdown()
  if not inCombat then text:SetMaxLines(0) end
  local key = panel.db.sortKey or "class"
  local arrow = panel.db.sortDescending and "▼" or "▲"
  if panel.sortPending then
    arrow = "|cffffa640" .. arrow .. "|r"
  elseif panel.sortLimited then
    arrow = "|cff999999" .. arrow .. "|r"
  end
  local title = panel.title .. (key == "class" and arrow or "◆")
  text:SetText(string.format("%s %d  %s", title, #panel.list, ns.Roster_ClassSummary(panel.list)))
  for _, header in ipairs(panel.sortHeaders) do
    header.text:SetText(header.caption .. (header.key == key and arrow or "◆"))
  end
  if not inCombat then
    local lines = math.max(1, text:GetNumLines())
    text:SetMaxLines(lines)
    panel.header:SetHeight(math.max(HEADER_H, math.ceil(lines * text:GetLineHeight()) + 2 * HEADER_PAD_Y))
  end
end

function ns.Panel_SetShown(panel, shown)
  if InCombatLockdown() then ns.pendingLayout = true panel.wantShown = shown return end
  panel.wantShown = nil
  panel.frame:SetShown(shown)
end

function ns.Panel_ApplySettings(panel)
  if InCombatLockdown() then
    panel.pendingPosition = true
    ns.pendingLayout = true
    return
  end
  panel.pendingPosition = nil
  ApplyPresentation(panel)
  ApplySecure(panel)
end

function ns.Panels_OnRegenEnabled()
  if not ns.pendingLayout then return end
  ns.pendingLayout = false
  for _, panel in pairs(ns.panels) do
    if panel.pendingDragStop then StopPanelDrag(panel) end
    if panel.pendingPosition then
      ApplyPresentation(panel)
      panel.pendingPosition = nil
    end
    if panel.wantShown ~= nil then ns.Panel_SetShown(panel, panel.wantShown) end
    ns.Panel_EnsureRows(panel, math.max(#panel.rows, #panel.sourceList))
    ns.Panel_SetList(panel, panel.sourceList)
  end
  ns.Core_UpdatePanelVisibility()
end
