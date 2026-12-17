local addonName, ns = ...

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UIParent = UIParent

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local WIDTH = 148
local COLUMN_GAP = 3
local ROW_H, ROW_H_COMPACT = 24, 14
local CAST_H = 8
local HEADER_H = 16
local HEADER_PAD_X, HEADER_PAD_Y = 4, 2
local SCORE_WIDTH = 46
local RANK_WIDTH = 36
local SCORE_END = WIDTH + (ns.Platform.Supports.ScoreTotals and 2 * SCORE_WIDTH or 0)
local CELL_WIDTH = SCORE_END + (ns.Platform.Supports.ScoreRank and RANK_WIDTH or 0)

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

  local cast = CreateFrame("StatusBar", nil, c)
  cast:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, 0)
  cast:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 0, 0)
  cast:SetHeight(CAST_H)
  cast:SetStatusBarTexture(BAR_TEXTURE)
  cast:SetStatusBarColor(1, 0.7, 0)
  local castBg = cast:CreateTexture(nil, "BACKGROUND")
  castBg:SetAllPoints()
  castBg:SetColorTexture(0, 0, 0, 0.6)
  local castText = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  castText:SetPoint("LEFT", CAST_H + 2, 0)
  castText:SetPoint("RIGHT", -2, 0)
  castText:SetJustifyH("LEFT")
  castText:SetWordWrap(false)
  local castIcon = cast:CreateTexture(nil, "OVERLAY")
  castIcon:SetSize(CAST_H, CAST_H)
  castIcon:SetPoint("LEFT", cast, "LEFT", 0, 0)
  cast.text, cast.icon = castText, castIcon
  cast:Hide()
  row.cast = cast

  if ns.Platform.Supports.ScoreTotals then
    row.damage = ScoreColumn(c, WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42)
    row.healing = ScoreColumn(c, SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67)
  end
  if ns.Platform.Supports.ScoreRank then
    row.rank = ScoreColumn(c, CELL_WIDTH, RANK_WIDTH, 0.8, 0.85, 1)
  end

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

local function ApplyPresentation(panel)
  local p = panel.db.point
  panel.frame:ClearAllPoints()
  panel.frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
  panel.frame:SetScale(panel.db.scale or 1)
  panel.frame:SetAlpha(panel.db.opacity / 100)
end

-- kind: "enemies" | "allies"; title: header prefix.
function ns.Panel_Create(kind, title)
  local panel = { kind = kind, title = title, rows = {}, list = {}, db = NukeBoxDB[kind] }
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
  header:SetScript("OnDragStart", function()
    if not NukeBoxDB.locked and not InCombatLockdown() then f:StartMoving() end
  end)
  header:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    SavePosition(panel)
  end)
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
  local secondOffset = CELL_WIDTH + COLUMN_GAP
  if ns.Platform.Supports.ScoreTotals then
    ScoreColumn(header, WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42, "伤害")
    ScoreColumn(header, SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67, "治疗")
    panel.secondDamage = ScoreColumn(header, secondOffset + WIDTH + SCORE_WIDTH, SCORE_WIDTH, 1, 0.75, 0.42, "伤害")
    panel.secondHealing = ScoreColumn(header, secondOffset + SCORE_END, SCORE_WIDTH, 0.55, 1, 0.67, "治疗")
    panel.secondDamage:Hide()
    panel.secondHealing:Hide()
  end
  if ns.Platform.Supports.ScoreRank then
    ScoreColumn(header, CELL_WIDTH, RANK_WIDTH, 0.8, 0.85, 1, "军阶")
    panel.secondRank = ScoreColumn(header, secondOffset + CELL_WIDTH, RANK_WIDTH, 0.8, 0.85, 1, "军阶")
    panel.secondRank:Hide()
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

local function RowHeight(panel, compact)
  if compact then return ROW_H_COMPACT end
  if panel.kind == "enemies" and NukeBoxDB.showCast then return ROW_H + CAST_H end
  return ROW_H
end

-- Secure part: positions, visibility, click attributes. Out of combat only.
local function ApplySecure(panel)
  local config = ns.CurrentBattlegroundSettings()
  local twoColumns = config and config.twoColumns == true
  local columns = twoColumns and 2 or 1
  panel.frame:SetWidth(columns * CELL_WIDTH + (columns - 1) * COLUMN_GAP)
  if panel.secondDamage then
    panel.secondDamage:SetShown(twoColumns == true)
    panel.secondHealing:SetShown(twoColumns == true)
  end
  if panel.secondRank then panel.secondRank:SetShown(twoColumns == true) end
  local compact = IsCompact(panel)
  local h = RowHeight(panel, compact)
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

function ns.Panel_SetList(panel, list)
  panel.list = list
  local compact = IsCompact(panel)
  for i, row in ipairs(panel.rows) do
    local rec = list[i]
    if row.rec and row.rec.row == row then row.rec.row = nil end
    row.rec = rec
    if rec then
      rec.row = row
      row.content:Show()
      ns.Row_SetCompact(row, compact, RowHeight(panel, compact))
      ns.Row_Refresh(row)
    else
      row.content:Hide()
    end
  end
  ns.Panel_UpdateHeader(panel)
  if InCombatLockdown() then
    ns.pendingLayout = true
  else
    ApplySecure(panel)
  end
end

function ns.Panel_UpdateHeader(panel)
  local text = panel.headerText
  local inCombat = InCombatLockdown()
  if not inCombat then text:SetMaxLines(0) end
  text:SetText(string.format("%s %d  %s", panel.title, #panel.list, ns.Roster_ClassSummary(panel.list)))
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
    if panel.pendingPosition then
      ApplyPresentation(panel)
      panel.pendingPosition = nil
    end
    if panel.wantShown ~= nil then ns.Panel_SetShown(panel, panel.wantShown) end
    ns.Panel_EnsureRows(panel, math.max(#panel.rows, #panel.list))
    ns.Panel_SetList(panel, panel.list)
  end
end
