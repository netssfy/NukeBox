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
  local border = m:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  CircleMask(m, border)
  local icon = m:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", -2, 2)
  local bg = m:CreateTexture(nil, "BORDER")
  bg:SetAllPoints(icon)
  bg:SetColorTexture(0, 0, 0, 1)
  bg:AddMaskTexture(CircleMask(m, icon))
  local dot = m:CreateTexture(nil, "OVERLAY")
  dot:SetPoint("TOP", m, "BOTTOM", 0, -1)
  dot:SetSize(5, 5)
  CircleMask(m, dot)
  m.icon, m.border, m.classDot = icon, border, dot
  m:Hide()
  return m
end

local function Layout(m, plate)
  local cfg = db()
  m:ClearAllPoints()
  m:SetPoint("BOTTOM", plate, "TOP", 0, cfg.offsetY)
  m:SetSize(cfg.size, cfg.size)
  m:SetAlpha(cfg.alpha)
end

local function ApplyTargetScale(m)
  local isTarget = m.key ~= nil and m.key == ns.targetKey
  m:SetScale(isTarget and db().targetScale or 1)
end

local function Show(unit, plate, classToken, side, key)
  local m = byPlate[plate]
  if not m then
    m = CreateMarker(plate)
    byPlate[plate] = m
  end
  Layout(m, plate)
  if not P.ClassIcon(classToken, m.icon) then return end
  local c = side == "enemy" and db().enemyColor or db().allyColor
  m.border:SetColorTexture(c[1], c[2], c[3], 1)
  m.classDot:SetColorTexture(P.ClassColor(classToken))
  m.key = key
  m.unit = unit
  byUnit[unit] = m
  ApplyTargetScale(m)
  m:Show()
end

local function Hide(unit)
  local m = byUnit[unit]
  if not m then return end
  byUnit[unit] = nil
  m.key, m.unit = nil, nil
  m:Hide()
end

-- Returns true when resolved (shown or deliberately skipped).
local function TryAttach(unit)
  local cfg = db()
  local plate = P.GetNamePlateFrame(unit)
  if not plate then return true end
  if P.IsPlayerUnit(unit) == false then return true end
  local key = P.UnitKey(unit)
  local rec = key and ns.players[key]
  local class = P.UnitClassToken(unit) or (rec and rec.classToken)
  local side = P.UnitSide(unit)
  if not side and rec then side = rec.isEnemy and "enemy" or "ally" end
  if not class or not side then return false end
  if side == "enemy" and not cfg.showEnemies then return true end
  if side == "ally" and not (cfg.showAllies and P.Supports.FriendlyNameplates) then return true end
  Show(unit, plate, class, side, key)
  return true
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
    ns.Print("友方姓名板不可用（forbidden），只显示敌方职业标记")
  end
end

function ns.Markers_OnTargetChanged()
  for _, m in pairs(byUnit) do ApplyTargetScale(m) end
end

function ns.Markers_Enable()
  if not db().enabled then return end
  ns.markersActive = true
  for i = 1, 100 do
    local unit = "nameplate" .. i
    if UnitExists(unit) then ns.Markers_OnPlateAdded(unit) end
  end
end

function ns.Markers_Disable()
  ns.markersActive = false
  for unit in pairs(byUnit) do Hide(unit) end
end

function ns.Markers_Refresh()
  ns.Markers_Disable()
  if ns.markersWanted then ns.Markers_Enable() end
end
