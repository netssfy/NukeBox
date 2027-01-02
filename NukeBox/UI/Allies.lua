local addonName, ns = ...

local P = ns.Platform
local sort, wipe = table.sort, wipe
local CreateFrame, C_Timer = CreateFrame, C_Timer
local InCombatLockdown = InCombatLockdown

-- Ally records are rebuilt on every GROUP_ROSTER_UPDATE: raidN changes on regroup.
ns.allies = {}
local byUnit = {}

local function byClassThenName(a, b)
  local ca, cb = a.classToken or "~", b.classToken or "~"
  if ca ~= cb then return ca < cb end
  return a.name < b.name
end

local function Configure(row, rec)
  row:SetAttribute("type1", "target")
  row:SetAttribute("unit", rec.unit)
  row:SetAttribute("type2", nil)
  row:SetAttribute("macrotext1", nil)
  row:SetAttribute("macrotext2", nil)
end

function ns.Allies_Init()
  local panel = ns.Panel_Create("allies", "己方")
  panel.Configure = Configure
  ns.allyPanel = panel
end

function ns.Allies_Rebuild()
  local panel = ns.allyPanel
  if not panel or not NukeBoxDB.allies.enabled or ns.testMode then return end
  local list = ns.allies
  local previous = {}
  for _, rec in ipairs(list) do previous[rec.unit] = rec end
  wipe(list)
  wipe(byUnit)
  for i = 1, P.GroupSize() do
    local unit = "raid" .. i
    local key = P.UnitKey(unit)
    if key then
      local scored = ns.players[key]
      local rec = previous[unit]
      if not rec or rec.key ~= key then
        rec = { key = key, name = key, unit = unit, units = {}, isAlly = true }
      end
      rec.classToken = P.UnitClassToken(unit) or (scored and scored.classToken)
      list[#list + 1] = rec
      byUnit[unit] = rec
    end
  end
  sort(list, byClassThenName)
  ns.Panel_EnsureRows(panel, math.max(P.BattlegroundSize(), #list))
  ns.Panel_SetList(panel, list)
end

function ns.Allies_RecForUnit(unit)
  return byUnit[unit]
end

function ns.Allies_Clear()
  wipe(ns.allies)
  wipe(byUnit)
  if ns.allyPanel then ns.Panel_SetList(ns.allyPanel, ns.allies) end
end

local healingFrame, healingTicker
local healingMoving, healingDragStopPending
local healingWanted, healingSettingsPending
local healingRows = {}
local ROW_WIDTH, ROW_HEIGHT, COLUMN_LENGTH = 176, 22, 20
local HEALING_CLASS_ORDER = {
  WARRIOR = 1, ROGUE = 2, PALADIN = 3, SHAMAN = 4, DRUID = 5,
  HUNTER = 6, MAGE = 7, WARLOCK = 8, PRIEST = 9,
}

local function StopHealingDrag()
  if not healingMoving then return end
  if InCombatLockdown() then
    healingDragStopPending = true
    return
  end
  healingMoving, healingDragStopPending = false, false
  healingFrame:StopMovingOrSizing()
  healingFrame:SetUserPlaced(false)
  local point, _, relativePoint, x, y = healingFrame:GetPoint(1)
  NukeBoxDB.healingList.point = { point, relativePoint, x, y }
end

function ns.Allies_ApplyHealingListPosition()
  if not healingFrame then return end
  if InCombatLockdown() then
    healingSettingsPending = true
    return
  end
  local config = NukeBoxDB.healingList
  if config.locked then StopHealingDrag() end
  healingFrame.handle:EnableMouse(not config.locked)
  if healingMoving then return end
  local point = config.point
  healingFrame:ClearAllPoints()
  if point then
    healingFrame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    healingFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -36, -150)
  end
end

local function CreateHealingRow(index)
  local button = CreateFrame("Button", nil, healingFrame, "SecureUnitButtonTemplate")
  button:SetSize(ROW_WIDTH, ROW_HEIGHT - 2)
  local unit = "raid" .. index
  Configure(button, { unit = unit })
  button:EnableMouse(true)
  button:RegisterForClicks(GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
  RegisterUnitWatch(button)

  local row = CreateFrame("StatusBar", nil, button)
  row:SetAllPoints()
  row:EnableMouse(false)
  row.button, row.unit = button, unit
  row:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  local background = row:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0.1, 0.1, 0.1, 0.9)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("LEFT", 2, 0)
  row.icon:SetSize(16, 16)
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", 22, 0)
  row.name:SetPoint("RIGHT", -4, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)

  -- Block input over a blank slot without changing the secure button in combat.
  local blocker = CreateFrame("Frame", nil, healingFrame)
  blocker:SetAllPoints(button)
  blocker:SetFrameLevel(button:GetFrameLevel() + 2)
  blocker:EnableMouse(true)
  blocker:Hide()
  row.blocker = blocker
  return row
end

local function LayoutHealingRows()
  local ordered = {}
  for i, row in ipairs(healingRows) do
    local class = P.UnitClassToken(row.unit)
    ordered[i] = { row = row, slot = i, rank = HEALING_CLASS_ORDER[class] or math.huge }
  end
  sort(ordered, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.slot < b.slot
  end)
  for i, entry in ipairs(ordered) do
    local button = entry.row.button
    local column = math.floor((i - 1) / COLUMN_LENGTH)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", healingFrame, "TOPLEFT",
      6 + column * (ROW_WIDTH + 4), -25 - ((i - 1) % COLUMN_LENGTH) * ROW_HEIGHT)
  end
end

local function UpdateHealingList()
  local spellID = P.GetHealingRangeSpell and P.GetHealingRangeSpell()
  for _, row in ipairs(healingRows) do
    local shown = row.button:IsShown()
    local inRange
    if shown then inRange = P.HealingGroupInRange(row.unit, spellID) end
    local visible = inRange == true and P.UnitStatus(row.unit) == nil
    row.blocker:SetShown(shown and not visible)
    row:SetShown(visible)
    if visible then
      local unit = row.unit
      local key = P.UnitKey(unit)
      local rec = byUnit[unit]
      local class = rec and rec.key == key and rec.classToken or P.UnitClassToken(unit)
      row.icon:SetShown(class ~= nil and P.ClassIcon(class, row.icon))
      row.name:SetText(key or "队友")
      row:SetStatusBarColor(P.ClassColor(class))
      P.SetHealth(row, unit)
    end
  end
end

function ns.Allies_RefreshHealingList()
  if not healingTicker or not healingWanted then return end
  if InCombatLockdown() then
    healingSettingsPending = true
  else
    LayoutHealingRows()
  end
  UpdateHealingList()
end

function ns.Allies_SetHealingListEnabled(enabled)
  healingWanted = enabled and P.Supports.HealingGroupRange
  if not healingWanted and not healingFrame then return end
  if InCombatLockdown() then
    healingSettingsPending = true
    return
  end
  healingSettingsPending = false
  if healingDragStopPending then StopHealingDrag() end
  if not healingWanted then
    if healingTicker then
      healingTicker:Cancel()
      healingTicker = nil
    end
    healingFrame:Hide()
    return
  end
  if not healingFrame then
    healingFrame = CreateFrame("Frame", nil, UIParent)
    healingFrame:SetMovable(true)
    healingFrame:SetClampedToScreen(true)
    local handle = CreateFrame("Frame", nil, healingFrame)
    handle:SetPoint("TOPLEFT")
    handle:SetSize(ROW_WIDTH + 12, 24)
    handle:RegisterForDrag("LeftButton")
    healingFrame.handle = handle
    handle:SetScript("OnDragStart", function()
      if NukeBoxDB.healingList.locked or InCombatLockdown() then return end
      healingMoving = true
      healingFrame:StartMoving()
    end)
    handle:SetScript("OnDragStop", StopHealingDrag)
    healingFrame:SetScript("OnHide", StopHealingDrag)
    local bg = handle:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.035, 0.045, 0.06, 0.85)
    healingFrame.title = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    healingFrame.title:SetPoint("TOPLEFT", 6, -6)
    healingFrame.title:SetText("可治疗队友 · 40 码距离")
  end
  local size = math.max(P.BattlegroundSize(), P.GroupSize(), 1)
  for i = #healingRows + 1, size do healingRows[i] = CreateHealingRow(i) end
  LayoutHealingRows()
  local columns = math.max(1, math.ceil(size / COLUMN_LENGTH))
  healingFrame:SetSize(columns * (ROW_WIDTH + 4) + 8,
    31 + math.min(size, COLUMN_LENGTH) * ROW_HEIGHT)
  ns.Allies_ApplyHealingListPosition()
  healingFrame:Show()
  UpdateHealingList()
  if not healingTicker then healingTicker = C_Timer.NewTicker(0.25, UpdateHealingList) end
end

function ns.Allies_HealingListOnRegenEnabled()
  if healingDragStopPending then StopHealingDrag() end
  if healingSettingsPending then ns.Allies_SetHealingListEnabled(healingWanted) end
end
