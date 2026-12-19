local addonName, ns = ...

local P = ns.Platform
local TITLE_WIDTH, TOGGLE_WIDTH, CONFIG_WIDTH = 88, 54, 52
local bar, title, toggles

function ns.Controls_Refresh()
  if not bar then return end
  local collapsed = NukeBoxDB.controls.collapsed
  title:SetText(collapsed and "NukeBox +" or "NukeBox −")
  bar:SetWidth(TITLE_WIDTH + CONFIG_WIDTH + (collapsed and 0 or #toggles * TOGGLE_WIDTH))
  for _, toggle in ipairs(toggles) do
    local checked = toggle.getChecked()
    toggle:SetEnabled(checked ~= nil)
    toggle:SetChecked(checked or false)
    toggle:SetShown(not collapsed)
  end
end

local function AddToggle(label, getChecked, setChecked)
  local toggle = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
  toggle:SetSize(22, 22)
  toggle:SetPoint("LEFT", bar, "LEFT", TITLE_WIDTH + #toggles * TOGGLE_WIDTH, 0)
  toggle:SetHitRectInsets(0, -30, 0, 0)
  local text = toggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  text:SetPoint("LEFT", toggle, "RIGHT", 0, 0)
  text:SetText(label)
  toggle.getChecked = getChecked
  toggle:SetScript("OnClick", function(self)
    setChecked(not not self:GetChecked())
    ns.Controls_Refresh()
    ns.Options_Refresh()
  end)
  toggles[#toggles + 1] = toggle
end

local function AddSettingToggle(label, getConfig, apply)
  AddToggle(label, function()
    local config = getConfig()
    if config then return config.enabled end
  end, function(checked)
    local config = getConfig()
    if not config then return end
    config.enabled = checked
    apply()
  end)
end

function ns.Controls_ApplyPosition()
  local point = NukeBoxDB.controls.point
  bar:ClearAllPoints()
  if point then
    bar:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    bar:SetPoint("TOP", UIParent, "TOP", 0, -34)
  end
end

function ns.Controls_Init()
  bar = CreateFrame("Frame", nil, UIParent)
  bar:SetHeight(26)
  bar:SetMovable(true)
  bar:SetClampedToScreen(true)
  ns.Controls_ApplyPosition()
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  title = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  title:SetSize(84, 22)
  title:SetPoint("LEFT", 2, 0)
  local dragged
  title:RegisterForDrag("LeftButton")
  title:SetScript("OnMouseDown", function() dragged = false end)
  title:SetScript("OnDragStart", function()
    dragged = true
    bar:StartMoving()
  end)
  title:SetScript("OnDragStop", function()
    bar:StopMovingOrSizing()
    bar:SetUserPlaced(false)
    local point, _, relativePoint, x, y = bar:GetPoint(1)
    NukeBoxDB.controls.point = { point, relativePoint, x, y }
  end)
  title:SetScript("OnClick", function()
    if dragged then return end
    NukeBoxDB.controls.collapsed = not NukeBoxDB.controls.collapsed
    ns.Controls_Refresh()
  end)
  local config = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  config:SetSize(CONFIG_WIDTH - 4, 22)
  config:SetPoint("RIGHT", -2, 0)
  config:SetText("配置")
  config:SetScript("OnClick", ns.Options_Open)
  toggles = {}
  AddSettingToggle("敌方", function() return NukeBoxDB.enemies end, ns.Settings_ApplyPanels)
  AddSettingToggle("己方", function() return NukeBoxDB.allies end, ns.Settings_ApplyPanels)
  AddSettingToggle("标记", function() return NukeBoxDB.markers end, ns.Settings_ApplyMarkers)
  if P.Supports.KeyCooldowns then
    AddSettingToggle("冷却", ns.KeyCooldowns_GetConfig, ns.KeyCooldowns_Refresh)
  end
  if P.Supports.BattlefieldMap then
    AddToggle("地图", P.IsBattlefieldMapShown, P.ToggleBattlefieldMap)
    P.ObserveBattlefieldMap(ns.Controls_Refresh)
  end
  if P.Supports.GraveyardTimer then
    ns.Graveyard_Init(bar)
    AddSettingToggle("墓地", function() return NukeBoxDB.graveyardTimer end, ns.Graveyard_ApplySettings)
  end
  if P.Supports.ObjectiveTimers then
    ns.ObjectiveTimers_Init(bar)
    AddSettingToggle("争夺", function() return NukeBoxDB.objectiveTimers end, ns.ObjectiveTimers_ApplyVisibility)
  end
  ns.Controls_Refresh()
end
