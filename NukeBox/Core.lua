local addonName, ns = ...

local P = ns.Platform
local C_Timer = C_Timer
local InCombatLockdown = InCombatLockdown
local UnitExists = UnitExists

local DEFAULTS = {
  version = 1,
  enemies = { enabled = true, point = { "CENTER", "UIParent", "CENTER", 300, 0 }, scale = 1.0, opacity = 80 },
  allies = { enabled = true, point = { "CENTER", "UIParent", "CENTER", -300, 0 }, scale = 1.0, opacity = 80 },
  locked = false,
  compactAt = 16,
  controls = { collapsed = false },
  objectiveTimers = { enabled = true },
  queueTimer = { enabled = true, locked = false },
  graveyardTimer = { enabled = true, locked = false },
  healingList = { locked = true },
  battlegrounds = {
    warsong = { enemies = true, allies = true, objectives = true },
    arathi = { enemies = true, allies = true, objectives = true },
    darkspear = { enemies = true, allies = true, objectives = true },
    alterac = { enemies = true, allies = true, objectives = true, twoColumns = false },
  },
  cooldowns = { characters = {} },
  spellProcs = { overpower = true, classes = {} },
  markers = {
    enabled = true,
    showEnemies = true,
    showAllies = true,
    healingView = false,
    size = 32,
    offsetY = 8,
    alpha = 1.0,
    enemyColor = { 1, 0.2, 0.2 },
    allyColor = { 0.2, 1, 0.2 },
    targetScale = 1.2,
    manageCVars = true,
    savedCVars = nil,
  },
}

function ns.GetSettingDefault(key, section)
  return (section and DEFAULTS[section] or DEFAULTS)[key]
end

local function FillDefaults(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then
        dst[k] = {}
        FillDefaults(dst[k], v)
      else
        dst[k] = v
      end
    elseif type(v) == "table" and type(dst[k]) == "table" and k ~= "point" and k ~= "enemyColor" and k ~= "allyColor" then
      FillDefaults(dst[k], v)
    end
  end
end

function ns.Print(msg)
  print("|cff33ff99NukeBox|r: " .. msg)
end

local f = CreateFrame("Frame")
ns.eventFrame = f
local active = false
local ticker = nil

-- Events only needed inside a battleground.
local BG_EVENTS = {
  "UPDATE_BATTLEFIELD_SCORE", "GROUP_ROSTER_UPDATE", "PVP_MATCH_STATE_CHANGED",
  "ARENA_OPPONENT_UPDATE", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
  "FORBIDDEN_NAME_PLATE_UNIT_ADDED", "PLAYER_FOCUS_CHANGED",
  "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "RAID_TARGET_UPDATE",
}

-- Rows to update for a unit token (enemy binding and/or ally raidN).
local function RowsForUnit(unit, fn)
  local rec = ns.Units_RecForToken(unit)
  if rec and rec.unit == unit and rec.row and rec.row.rec == rec then fn(rec.row) end
  local ally = ns.Allies_RecForUnit(unit)
  if ally and ally.row and ally.row.rec == ally then fn(ally.row) end
end

local function UpdateTargetKey()
  ns.targetKey = UnitExists("target") and P.UnitKey("target") or nil
end

local function RefreshAllStates()
  for _, panel in pairs(ns.panels) do
    for _, row in ipairs(panel.rows) do
      if row.rec then ns.Row_UpdateState(row) end
    end
  end
end

local function RefreshEnemies()
  if ns.testMode then return end
  if ns.Roster_Refresh() then
    ns.Panel_EnsureRows(ns.enemyPanel, math.max(P.BattlegroundSize(), #ns.enemyOrder))
    ns.Panel_SetList(ns.enemyPanel, ns.enemyOrder)
    ns.Core_UpdatePanelVisibility()
    ns.Units_RescanAll()
    ns.Allies_Rebuild() -- scoreboard may fill in missing ally classes
  end
  for _, panel in pairs(ns.panels) do
    ns.Panel_RefreshSort(panel)
    for _, row in ipairs(panel.rows) do ns.Row_UpdateScore(row) end
  end
end

function ns.CurrentBattlegroundSettings()
  if ns.testMode then return NukeBoxDB.battlegrounds[ns.testBattlegroundKey] end
  local battleground = P.GetBattleground and P.GetBattleground()
  return battleground and NukeBoxDB.battlegrounds[battleground.key]
end

function ns.Core_UpdatePanelVisibility()
  local shown = active or ns.testMode
  local config = ns.CurrentBattlegroundSettings()
  ns.Panel_SetShown(ns.enemyPanel, shown and (not config or config.enemies)
    and NukeBoxDB.enemies.enabled and #ns.enemyPanel.list > 0)
  ns.Panel_SetShown(ns.allyPanel, shown and (not config or config.allies) and NukeBoxDB.allies.enabled)
end

local function ClearHealerMarks()
  wipe(ns.enemyPanel.healerMarks)
  wipe(ns.allyPanel.healerMarks)
end

local function Activate()
  if active then return end
  active = true
  ClearHealerMarks()
  ns.testMode = false
  for _, e in ipairs(BG_EVENTS) do f:RegisterEvent(e) end
  local size = P.BattlegroundSize()
  ns.Panel_EnsureRows(ns.enemyPanel, size)
  ns.Panel_EnsureRows(ns.allyPanel, size)
  ns.Panel_SetList(ns.enemyPanel, ns.enemyOrder)
  ns.Core_UpdatePanelVisibility()
  ns.Allies_Rebuild()
  ns.Allies_SetHealingListEnabled(NukeBoxDB.markers.healingView)
  P.RequestScores()
  ticker = C_Timer.NewTicker(5, P.RequestScores)
  ns.NameplateCVars_Enter()
  ns.markersWanted = true
  ns.Markers_Enable()
end

local function Deactivate()
  if not active then return end
  active = false
  for _, e in ipairs(BG_EVENTS) do f:UnregisterEvent(e) end
  if ticker then ticker:Cancel() ticker = nil end
  ns.markersWanted = false
  ns.Markers_Disable()
  ClearHealerMarks()
  ns.Roster_Reset()
  ns.Allies_Clear()
  ns.Allies_SetHealingListEnabled(false)
  ns.Panel_SetList(ns.enemyPanel, ns.enemyOrder)
  ns.Panel_SetShown(ns.enemyPanel, false)
  ns.Panel_SetShown(ns.allyPanel, false)
  ns.NameplateCVars_Leave()
end

-- Re-evaluate state after test mode or settings changes.
function ns.Core_Refresh()
  if P.IsInBattleground() then
    if active then
      ns.Panel_SetList(ns.enemyPanel, ns.enemyOrder)
      ns.Core_UpdatePanelVisibility()
      if NukeBoxDB.allies.enabled then ns.Allies_Rebuild() end
    else
      Activate()
    end
  else
    active = true -- force full teardown of test-mode panels
    Deactivate()
  end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= addonName then return end
  f:UnregisterEvent("ADDON_LOADED")
  NukeBoxDB = NukeBoxDB or {}
  FillDefaults(NukeBoxDB, DEFAULTS)
  NukeBoxDB.version = DEFAULTS.version
  ns.enemyPanel = ns.Panel_Create("enemies", "敌方")
  ns.enemyPanel.Configure = function(row, rec)
    row:SetAttribute("unit", nil)
    row:SetAttribute("type1", "macro")
    row:SetAttribute("macrotext1", P.TargetMacro(rec.name))
    row:SetAttribute("type2", "macro")
    row:SetAttribute("macrotext2", P.FocusMacro(rec.name))
  end
  ns.Allies_Init()
  if P.Supports.KeyCooldowns then ns.KeyCooldowns_Init() end
  if P.Supports.SpellProcAlerts then ns.SpellProcs_Init() end
  ns.Options_Init()
  ns.Controls_Init()
  if P.Supports.QueueInviteTimer then ns.QueueTimer_Init() end
end

function handlers.PLAYER_ENTERING_WORLD()
  local inBG = P.IsInBattleground()
  ns.NameplateCVars_OnLogin(inBG)
  if inBG then
    Activate()
  else
    Deactivate()
  end
end
handlers.ZONE_CHANGED_NEW_AREA = handlers.PLAYER_ENTERING_WORLD

function handlers.PLAYER_REGEN_ENABLED()
  ns.Panels_OnRegenEnabled()
  ns.Allies_HealingListOnRegenEnabled()
  ns.NameplateCVars_OnRegenEnabled()
  if active and not ns.testMode then P.RequestScores() end
end

function handlers.UPDATE_BATTLEFIELD_SCORE()
  RefreshEnemies()
end

function handlers.GROUP_ROSTER_UPDATE()
  ns.Allies_Rebuild()
  ns.Allies_RefreshHealingList()
end

function handlers.PVP_MATCH_STATE_CHANGED()
  if P.IsMatchComplete() and ticker then
    ticker:Cancel()
    ticker = nil
    P.RequestScores()
  end
end

function handlers.ARENA_OPPONENT_UPDATE(unit, reason)
  if reason == "cleared" then ns.Units_Unbind(unit) end
  ns.Units_RescanCarriers()
end

function handlers.NAME_PLATE_UNIT_ADDED(unit)
  ns.Units_BindWithRetry(unit)
  ns.Markers_OnPlateAdded(unit)
end

function handlers.NAME_PLATE_UNIT_REMOVED(unit)
  ns.Units_Unbind(unit)
  ns.Markers_OnPlateRemoved(unit)
end

function handlers.FORBIDDEN_NAME_PLATE_UNIT_ADDED(unit)
  ns.Markers_OnForbiddenPlateAdded(unit)
end

function handlers.PLAYER_TARGET_CHANGED()
  UpdateTargetKey()
  if active then
    if UnitExists("target") then ns.Units_Bind("target") else ns.Units_Unbind("target") end
  end
  ns.Markers_OnTargetChanged()
  RefreshAllStates()
end

function handlers.PLAYER_FOCUS_CHANGED()
  if UnitExists("focus") then ns.Units_Bind("focus") else ns.Units_Unbind("focus") end
end

function handlers.UNIT_HEALTH(unit)
  RowsForUnit(unit, ns.Row_UpdateHealth)
end
handlers.UNIT_MAXHEALTH = handlers.UNIT_HEALTH
handlers.UNIT_CONNECTION = handlers.UNIT_HEALTH

function handlers.RAID_TARGET_UPDATE()
  for _, panel in pairs(ns.panels) do
    for _, row in ipairs(panel.rows) do
      if row.rec and not row.rec.test then ns.Row_UpdateRaidIcon(row) end
    end
  end
end

f:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
if P.TargetAuraEvent then
  handlers[P.TargetAuraEvent] = ns.Markers_OnTargetAurasChanged
  f:RegisterUnitEvent(P.TargetAuraEvent, "target")
  if P.TargetAuraSpellEvent then
    handlers[P.TargetAuraSpellEvent] = ns.Markers_OnTargetAurasChanged
    f:RegisterEvent(P.TargetAuraSpellEvent)
  end
end

-- Slash commands ------------------------------------------------------------

local HELP = {
  "/nb config — 打开配置页面",
  "/nb graveyard — 查看墓地计时诊断",
  "/nb lock | unlock — 锁定 / 解锁拖动",
  "/nb scale <0.5-2> — 缩放两个面板",
  "/nb test [10|15|40] — 测试模式",
  "/nb allies on|off — 队友面板",
  "/nb reset — 重置位置和设置",
  "/nb markers — 开 / 关职业标记",
  "/nb markers enemy | ally — 分别开关敌方 / 友方标记",
  "/nb markers size <16-64> — 标记大小",
  "/nb markers cvars on|off — 自动开关姓名板",
  "/nb markers test — 在战场外对附近玩家显示标记",
}

local function ApplyPanels()
  for _, panel in pairs(ns.panels) do ns.Panel_ApplySettings(panel) end
  if InCombatLockdown() then ns.Print("战斗中，脱战后生效") end
end

function ns.Settings_ApplyPanels()
  ns.Panel_SetList(ns.enemyPanel, ns.enemyPanel.sourceList)
  if active and not ns.testMode then
    if NukeBoxDB.allies.enabled then ns.Allies_Rebuild() end
  elseif ns.testMode then
    ns.Panel_SetList(ns.allyPanel, ns.allyPanel.sourceList)
  end
  ns.Core_UpdatePanelVisibility()
  ApplyPanels()
  ns.Controls_Refresh()
end

function ns.Settings_ApplyHealingView()
  ns.Markers_Refresh()
  ns.Allies_SetHealingListEnabled(active and NukeBoxDB.markers.healingView)
end

function ns.Settings_ApplyMarkers()
  if active then ns.NameplateCVars_Refresh() end
  ns.Settings_ApplyHealingView()
  ns.Controls_Refresh()
end

function ns.Settings_Reset()
  local saved = NukeBoxDB.markers.savedCVars
  wipe(NukeBoxDB)
  FillDefaults(NukeBoxDB, DEFAULTS)
  NukeBoxDB.markers.savedCVars = saved
  for kind, panel in pairs(ns.panels) do panel.db = NukeBoxDB[kind] end
  ns.Controls_ApplyPosition()
  ns.ObjectiveTimers_ApplyPosition()
  ns.ObjectiveTimers_ApplyVisibility()
  if P.Supports.QueueInviteTimer then ns.QueueTimer_ApplySettings() end
  if P.Supports.GraveyardTimer then ns.Graveyard_ApplySettings() end
  ns.Settings_ApplyPanels()
  ns.Settings_ApplyMarkers()
  if P.Supports.KeyCooldowns then ns.KeyCooldowns_Refresh() end
  if P.Supports.SpellProcAlerts then ns.SpellProcs_Rebuild() end
  ns.Options_Refresh()
  ns.Print("已重置")
end

local function MarkersCommand(arg, value)
  local m = NukeBoxDB.markers
  if arg == "" then
    m.enabled = not m.enabled
    ns.Print("职业标记：" .. (m.enabled and "开" or "关"))
  elseif arg == "enemy" then
    m.showEnemies = not m.showEnemies
    ns.Print("敌方标记：" .. (m.showEnemies and "开" or "关"))
  elseif arg == "ally" then
    m.showAllies = not m.showAllies
    ns.Print("友方标记：" .. (m.showAllies and "开" or "关"))
    if not P.Supports.FriendlyNameplates then ns.Print("友方姓名板不可用") end
  elseif arg == "size" then
    local n = tonumber(value)
    if not n or n < 16 or n > 64 then ns.Print("用法：/nb markers size <16-64>") return end
    m.size = n
    ns.Markers_Refresh()
    return
  elseif arg == "cvars" then
    m.manageCVars = value == "on"
    ns.Print("自动开关姓名板：" .. (m.manageCVars and "开" or "关"))
  elseif arg == "test" then
    ns.markersWanted = not ns.markersWanted
    if not active then
      local fn = ns.markersWanted and f.RegisterEvent or f.UnregisterEvent
      fn(f, "NAME_PLATE_UNIT_ADDED")
      fn(f, "NAME_PLATE_UNIT_REMOVED")
    end
    ns.Print("标记测试：" .. (ns.markersWanted and "开（需要打开姓名板）" or "关"))
    ns.Markers_Refresh()
    return
  else
    ns.Print("未知参数，输入 /nb 查看帮助")
    return
  end
  ns.Settings_ApplyMarkers()
end

SLASH_NUKEBOX1 = "/nb"
SlashCmdList.NUKEBOX = function(msg)
  local cmd, arg, value = strsplit(" ", (msg or ""):lower())
  arg = arg or ""
  if cmd == "config" then
    ns.Options_Open()
  elseif cmd == "graveyard" then
    if P.Supports.GraveyardTimer then ns.Graveyard_Diagnostics() end
  elseif cmd == "lock" or cmd == "unlock" then
    NukeBoxDB.locked = cmd == "lock"
    ns.Print(NukeBoxDB.locked and "已锁定" or "已解锁")
  elseif cmd == "scale" then
    local n = tonumber(arg)
    if not n or n < 0.5 or n > 2 then ns.Print("用法：/nb scale <0.5-2>") return end
    NukeBoxDB.enemies.scale = n
    NukeBoxDB.allies.scale = n
    ApplyPanels()
  elseif cmd == "test" then
    local n = tonumber(arg)
    if n and n ~= 10 and n ~= 15 and n ~= 40 then ns.Print("用法：/nb test [10|15|40]") return end
    ns.TestMode_Toggle(n)
  elseif cmd == "allies" then
    if arg ~= "on" and arg ~= "off" then ns.Print("用法：/nb allies on|off") return end
    NukeBoxDB.allies.enabled = arg == "on"
    ns.Settings_ApplyPanels()
  elseif cmd == "reset" then
    ns.Settings_Reset()
  elseif cmd == "markers" then
    MarkersCommand(arg, value)
  else
    for _, line in ipairs(HELP) do ns.Print(line) end
  end
  ns.Options_Refresh()
end
