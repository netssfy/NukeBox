local addonName, ns = ...

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UIParent = UIParent

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local WIDTH = 200
local ROW_H, ROW_H_COMPACT = 24, 14
local CAST_H = 8
local HEADER_H = 16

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

-- Row: secure button (click target) + non-secure `content` child holding every
-- visual, so data can be shown/cleared in combat without touching the button.
local function CreateRow(panel, index)
  local row = CreateFrame("Button", nil, panel.frame, "SecureActionButtonTemplate")
  row:RegisterForClicks(GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
  row:SetSize(WIDTH, ROW_H)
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
  health:SetPoint("TOPRIGHT", -1, -1)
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
  castText:SetPoint("LEFT", 2, 0)
  castText:SetPoint("RIGHT", -2, 0)
  castText:SetJustifyH("LEFT")
  castText:SetWordWrap(false)
  local castIcon = cast:CreateTexture(nil, "OVERLAY")
  castIcon:SetSize(CAST_H, CAST_H)
  castIcon:SetPoint("RIGHT", cast, "LEFT", 0, 0)
  cast.text, cast.icon = castText, castIcon
  cast:Hide()
  row.cast = cast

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

local function RestorePosition(panel)
  local p = panel.db.point
  panel.frame:ClearAllPoints()
  panel.frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
  panel.frame:SetScale(panel.db.scale or 1)
end

-- kind: "enemies" | "allies"; title: header prefix.
function ns.Panel_Create(kind, title)
  local panel = { kind = kind, title = title, rows = {}, list = {}, db = NukeBoxDB[kind] }
  local f = CreateFrame("Frame", "NukeBox" .. kind .. "Panel", UIParent)
  f:SetSize(WIDTH, HEADER_H)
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
  text:SetPoint("LEFT", 4, 0)
  text:SetPoint("RIGHT", -4, 0)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  panel.header, panel.headerText = header, text

  RestorePosition(panel)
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
  local compact = IsCompact(panel)
  local h = RowHeight(panel, compact)
  local list = panel.list
  local prev = panel.header
  for i, row in ipairs(panel.rows) do
    local rec = list[i]
    if rec then
      row:SetHeight(h)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -1)
      prev = row
      if panel.Configure then panel.Configure(row, rec) end
      row:Show()
    else
      row:Hide()
    end
  end
  panel.frame:SetHeight(HEADER_H + #list * (h + 1))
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
  panel.headerText:SetText(string.format("%s %d  %s", panel.title, #panel.list, ns.Roster_ClassSummary(panel.list)))
end

function ns.Panel_SetShown(panel, shown)
  if InCombatLockdown() then ns.pendingLayout = true panel.wantShown = shown return end
  panel.wantShown = nil
  panel.frame:SetShown(shown)
end

function ns.Panel_ApplySettings(panel)
  if InCombatLockdown() then ns.pendingLayout = true return end
  RestorePosition(panel)
  ApplySecure(panel)
end

function ns.Panels_OnRegenEnabled()
  if not ns.pendingLayout then return end
  ns.pendingLayout = false
  for _, panel in pairs(ns.panels) do
    if panel.wantShown ~= nil then ns.Panel_SetShown(panel, panel.wantShown) end
    ns.Panel_EnsureRows(panel, math.max(#panel.rows, #panel.list))
    ns.Panel_SetList(panel, panel.list)
  end
end
