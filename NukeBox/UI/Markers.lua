local addonName, ns = ...

local P = ns.Platform
local CreateFrame = CreateFrame
local C_Timer = C_Timer
local UnitExists = UnitExists

-- Markers are plain frames parented to Blizzard plates. Blizzard frames are
-- never modified; no OnUpdate.
local byPlate = {}  -- plate -> marker (pool, reused)
local byUnit = {}   -- nameplateN -> marker
ns.markersActive = false

local function db() return NukeBoxDB.markers end

local function CircleMask(marker, texture)
  local mask = marker:CreateMaskTexture()
  mask:SetAllPoints(texture)
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
    "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  texture:AddMaskTexture(mask)
  return mask
end

local function CreateMarker(plate)
  local m = CreateFrame("Frame", nil, plate)
  m:SetFrameStrata("HIGH")
  local class = CreateFrame("Frame", nil, m)
  class:SetAllPoints()
  local border = class:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  CircleMask(class, border)
  local icon = class:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", -2, 2)
  local bg = class:CreateTexture(nil, "BORDER")
  bg:SetAllPoints(icon)
  bg:SetColorTexture(0, 0, 0, 1)
  bg:AddMaskTexture(CircleMask(class, icon))
  local dot = class:CreateTexture(nil, "OVERLAY")
  dot:SetPoint("TOP", class, "BOTTOM", 0, -1)
  dot:SetSize(5, 5)
  CircleMask(class, dot)
  m.class = class
  m.icon, m.border, m.classDot = icon, border, dot

  local badge = CreateFrame("Frame", nil, m)
  badge:SetSize(24, 24)
  local rim = badge:CreateTexture(nil, "BACKGROUND")
  rim:SetAllPoints()
  rim:SetColorTexture(0.3, 1, 0.5, 1)
  local fill = badge:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 2, -2)
  fill:SetPoint("BOTTOMRIGHT", -2, 2)
  fill:SetColorTexture(0.04, 0.18, 0.09, 1)
  local horizontal = badge:CreateTexture(nil, "ARTWORK")
  horizontal:SetPoint("CENTER")
  horizontal:SetSize(14, 4)
  horizontal:SetColorTexture(1, 1, 1, 1)
  local vertical = badge:CreateTexture(nil, "ARTWORK")
  vertical:SetPoint("CENTER")
  vertical:SetSize(4, 14)
  vertical:SetColorTexture(1, 1, 1, 1)
  m.healerIcon = badge
  m:Hide()
  return m
end

local function Layout(m, plate)
  local cfg = db()
  m:ClearAllPoints()
  m:SetPoint("BOTTOM", plate, "TOP", 0, cfg.offsetY)
  m:SetSize(cfg.size, cfg.size)
  m.class:SetAlpha(cfg.alpha)
end

local function ApplyTargetScale(m)
  local isTarget = m.key ~= nil and m.key == ns.targetKey
  m:SetScale(isTarget and db().targetScale or 1)
end

function ns.Markers_IsVisible(side, key)
  for _, m in pairs(byUnit) do
    if m.side == side and m.key == key and m.healerIcon:IsVisible() then return true end
  end
  return false
end

local function Show(unit, plate, classToken, side, key, marked)
  local m = byPlate[plate]
  if not m then
    m = CreateMarker(plate)
    byPlate[plate] = m
  end
  if m.unit and m.unit ~= unit then byUnit[m.unit] = nil end
  Layout(m, plate)
  local classShown = classToken ~= nil and P.ClassIcon(classToken, m.icon)
  m.class:SetShown(classShown)
  if classShown then
    local c = side == "enemy" and db().enemyColor or db().allyColor
    m.border:SetColorTexture(c[1], c[2], c[3], 1)
    m.classDot:SetColorTexture(P.ClassColor(classToken))
  end
  m.healerIcon:ClearAllPoints()
  m.healerIcon:SetPoint("BOTTOM", m, classShown and "TOP" or "BOTTOM", 0, classShown and 3 or 0)
  m.healerIcon:SetShown(marked)
  m.key = key
  m.side = side
  m.unit = unit
  byUnit[unit] = m
  ApplyTargetScale(m)
  m:SetShown(classShown or marked)
end

local function Hide(unit)
  local m = byUnit[unit]
  if not m then return end
  byUnit[unit] = nil
  m.key, m.side, m.unit = nil, nil, nil
  m:Hide()
end

-- Returns true when resolved (shown or deliberately skipped).
local function TryAttach(unit)
  local cfg = db()
  local plate = P.GetNamePlateFrame(unit)
  if not plate or P.IsPlayerUnit(unit) == false then
    Hide(unit)
    return true
  end
  local key = P.UnitKey(unit)
  local rec = key and ns.players[key]
  local side = P.UnitSide(unit)
  if not side and rec then side = rec.isEnemy and "enemy" or "ally" end
  if not side or (side == "ally" and not P.Supports.FriendlyNameplates) then
    Hide(unit)
    return side ~= nil
  end
  local panel = side == "enemy" and ns.enemyPanel or ns.allyPanel
  local marked = panel ~= nil and key ~= nil and panel.healerMarks[key] == true
  local showClass = cfg.enabled and ((side == "enemy" and cfg.showEnemies)
    or (side == "ally" and cfg.showAllies))
  local class = showClass and (P.UnitClassToken(unit) or (rec and rec.classToken)) or nil
  if class or marked then
    Hide(unit)
    Show(unit, plate, class, side, key, marked)
  else
    Hide(unit)
  end
  return key ~= nil and (not showClass or class ~= nil)
end

function ns.Markers_OnPlateAdded(unit)
  if not ns.markersActive then return end
  if TryAttach(unit) then return end
  C_Timer.After(0.1, function()
    if ns.markersActive and UnitExists(unit) then TryAttach(unit) end
  end)
end

function ns.Markers_OnPlateRemoved(unit)
  Hide(unit)
end

-- Friendly plates handed out as forbidden: ally markers cannot be attached.
function ns.Markers_OnForbiddenPlateAdded(unit)
  if not P.Supports.FriendlyNameplates then return end
  if P.UnitSide(unit) == "ally" then
    P.Supports.FriendlyNameplates = false
    ns.Markers_UpdateHealerMarks()
    ns.Print("友方姓名板不可用（forbidden），只显示敌方职业标记")
  end
end

function ns.Markers_OnTargetChanged()
  for _, m in pairs(byUnit) do ApplyTargetScale(m) end
end

function ns.Markers_UpdateHealerMarks()
  if not ns.markersActive then return end
  for i = 1, 100 do
    local unit = "nameplate" .. i
    if UnitExists(unit) then ns.Markers_OnPlateAdded(unit) end
  end
end

function ns.Markers_Enable()
  ns.markersActive = true
  ns.Markers_UpdateHealerMarks()
end

function ns.Markers_Disable()
  ns.markersActive = false
  for unit in pairs(byUnit) do Hide(unit) end
end

function ns.Markers_Refresh()
  ns.Markers_Disable()
  if ns.markersWanted then ns.Markers_Enable() end
end
