local addonName, ns = ...

local P = ns.Platform
local SIZE, GAP, PADDING = 38, 5, 5
local ROW_HEIGHT, ROW_GAP, GROUP_PADDING, GRIP_HEIGHT = SIZE + 2 * PADDING, 3, 4, 26
local GRIP_WIDTH = 270
local ACCENT_WIDTH = 4
local DEFAULT_BACKGROUND_OPACITY = 88
local COLORS = { { 0.94, 0.28, 0.28 }, { 0.27, 0.58, 1 }, { 0.29, 0.80, 0.42 } }
local bar, centerAnchor, centerPlaceholder, groupGrip
local groupMoving
local rows = {}
local voiceEntries = {}
local voiceLayout
local voicePending = false
local voiceErrorReported = false
local voiceTest
local lastBlockedVoice

function ns.KeyCooldowns_GetConfig()
  local key = P.CharacterKey()
  if not key then return nil end
  local characters = NukeBoxDB.cooldowns.characters
  if not characters[key] then
    characters[key] = { enabled = true, voice = true }
  end
  local config = characters[key]
  if config.voice == nil then config.voice = true end
  if type(config.voiceDisabled) ~= "table" then config.voiceDisabled = {} end
  if config.voiceRate == nil then config.voiceRate = P.GetCooldownVoiceRate() end
  if config.locked == nil then config.locked = true end
  if config.backgroundOpacity == nil then config.backgroundOpacity = DEFAULT_BACKGROUND_OPACITY end
  if config.centerLocked == nil then config.centerLocked = true end
  if config.centerDuration == nil then config.centerDuration = 2.5 end
  if not config.groupPosition and config.positions then
    for i = 1, #COLORS do
      local position = config.positions[i]
      if position and position.x and position.y then
        config.groupPosition = {
          x = position.x - GROUP_PADDING / UIParent:GetWidth(),
          y = position.y + (i * ROW_HEIGHT + (i - 1) * ROW_GAP + GROUP_PADDING) / UIParent:GetHeight(),
        }
        break
      end
    end
    config.positions = nil
  end
  return config
end

local function VoiceEntryKey(entry)
  if entry.slot and entry.itemID then return "item:" .. entry.itemID end
  local spellID = not entry.slot and (entry.baseSpellID or entry.chargeSpellID or entry.spellID)
  if spellID then return "spell:" .. spellID end
  return "entry:" .. entry.id
end

local function IsVoiceEntryEnabled(config, entry)
  return config and not config.voiceDisabled[VoiceEntryKey(entry)]
end

function ns.KeyCooldowns_GetVoiceLayout()
  return voiceLayout
end

function ns.KeyCooldowns_IsVoiceEntryEnabled(entry)
  return IsVoiceEntryEnabled(ns.KeyCooldowns_GetConfig(), entry)
end

function ns.KeyCooldowns_SetVoiceEntryEnabled(entry, enabled)
  local config = ns.KeyCooldowns_GetConfig()
  if config then config.voiceDisabled[VoiceEntryKey(entry)] = not enabled and true or nil end
end

local function QueueVoice(entry)
  local config = ns.KeyCooldowns_GetConfig()
  if not P.Supports.CooldownVoice or not config or not config.voice or not IsVoiceEntryEnabled(config, entry) then return end
  voiceEntries[#voiceEntries + 1] = entry
  if voicePending then return end
  voicePending = true
  C_Timer.After(0.22, function()
    voicePending = false
    local entries = voiceEntries
    voiceEntries = {}
    local current = ns.KeyCooldowns_GetConfig()
    if not current or not current.enabled or not current.voice then return end
    local names = {}
    for _, item in ipairs(entries) do
      if IsVoiceEntryEnabled(current, item) then names[#names + 1] = item.name or "技能" end
    end
    if #names > 0 then
      local ok, detail = P.SpeakCooldown(table.concat(names, "、") .. "，已就绪", current.voiceRate)
      if not ok and not voiceErrorReported then
        ns.Print("冷却语音不可用：" .. detail)
      end
      voiceErrorReported = not ok
    end
  end)
end

local function PlaceGroup()
  if not bar or groupMoving then return end
  local config = ns.KeyCooldowns_GetConfig()
  local position = config and config.groupPosition
  bar:ClearAllPoints()
  if position then
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
      position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
  else
    bar:SetPoint("TOP", UIParent, "BOTTOM", 0, 330)
  end
end

local function StopGroupDrag()
  if not groupMoving then return end
  groupMoving = false
  bar:StopMovingOrSizing()
  bar:SetUserPlaced(false)
  local config = ns.KeyCooldowns_GetConfig()
  local x, y = bar:GetLeft(), bar:GetTop()
  if config and x and y then
    config.groupPosition = { x = x / UIParent:GetWidth(), y = y / UIParent:GetHeight() }
    PlaceGroup()
  end
end

local function LayoutGroup()
  if not bar then return end
  local config = ns.KeyCooldowns_GetConfig()
  local enabled = config and config.enabled
  local unlocked = enabled and not config.locked
  if not unlocked then StopGroupDrag() end
  bar:EnableMouse(not not unlocked)
  bar:SetFrameStrata(unlocked and "TOOLTIP" or "MEDIUM")
  groupGrip:SetShown(not not unlocked)

  local width = unlocked and GRIP_WIDTH or 0
  local visible = {}
  for _, row in ipairs(rows) do
    local shown = enabled and (row.hasItems or unlocked)
    if shown then
      visible[#visible + 1] = row
      width = math.max(width, row.contentWidth)
    end
    row:SetShown(not not shown)
    row.emptyHint:SetShown(not not (shown and not row.hasItems))
  end

  local top = GROUP_PADDING + (unlocked and GRIP_HEIGHT or 0)
  for i, row in ipairs(visible) do
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", bar, "TOPLEFT", GROUP_PADDING, -top - (i - 1) * (ROW_HEIGHT + ROW_GAP))
    row:SetWidth(width)
  end
  bar:SetWidth(math.max(1, width + 2 * GROUP_PADDING))
  bar:SetHeight(math.max(1, top + #visible * (ROW_HEIGHT + ROW_GAP) - ROW_GAP + GROUP_PADDING))
  bar:SetShown(#visible > 0)
end

local SortRow

local function DrawIcon(icon, x, scale, alpha)
  icon.x, icon.scale, icon.opacity = x, scale, alpha
  icon:SetScale(scale)
  icon:SetAlpha(alpha)
  icon:ClearAllPoints()
  icon:SetPoint("CENTER", icon.row, "LEFT", x / scale, 0)
end

local function AnimateIcon(icon, x, scale, alpha, duration, exiting)
  if icon.motion and icon.motion.x == x and icon.motion.scale == scale and icon.motion.alpha == alpha then
    return
  end
  icon.motion = {
    x = x, scale = scale, alpha = alpha, duration = duration, elapsed = 0,
    fromX = icon.x, fromScale = icon.scale, fromAlpha = icon.opacity,
  }
  icon:SetScript("OnUpdate", function(self, elapsed)
    local motion = self.motion
    motion.elapsed = motion.elapsed + elapsed
    local progress = math.min(1, motion.elapsed / motion.duration)
    local t = 1 - (1 - progress) ^ 3
    DrawIcon(self,
      motion.fromX + (motion.x - motion.fromX) * t,
      motion.fromScale + (motion.scale - motion.fromScale) * t,
      motion.fromAlpha + (motion.alpha - motion.fromAlpha) * t)
    if progress < 1 then return end
    self.motion = nil
    self:SetScript("OnUpdate", nil)
    if exiting and not self.active then
      self.exiting = false
      self:Hide()
      self.x = nil
      SortRow(self.row)
      LayoutGroup()
    end
  end)
end

local function StopIconMotion(icon)
  icon.motion = nil
  icon:SetScript("OnUpdate", nil)
end

SortRow = function(row, force)
  local visible = {}
  local exiting = false
  for _, icon in ipairs(row.icons) do
    if icon.active then
      visible[#visible + 1] = icon
    elseif icon.exiting then
      exiting = true
    else
      StopIconMotion(icon)
      icon:Hide()
      icon.x = nil
    end
  end
  table.sort(visible, function(a, b)
    local left = a.seconds or math.huge
    local right = b.seconds or math.huge
    if left ~= right then return left < right end
    return a.order < b.order
  end)
  local width = math.max(1, math.min(740, UIParent:GetWidth() - 24) - 2 * GROUP_PADDING - 2 * PADDING - ACCENT_WIDTH)
  local iconsWidth = math.max(SIZE, #visible * (SIZE + GAP) - GAP)
  local scale = math.min(1, width / iconsWidth)
  local rowWidth = 2 * PADDING + ACCENT_WIDTH + iconsWidth * scale
  if exiting then rowWidth = math.max(rowWidth, row.contentWidth) end
  row.contentWidth = rowWidth
  row.hasItems = #visible > 0 or exiting
  for i, icon in ipairs(visible) do
    local x = PADDING + ACCENT_WIDTH + ((i - 1) * (SIZE + GAP) + SIZE / 2) * scale
    if force then
      StopIconMotion(icon)
      DrawIcon(icon, x, scale, 1)
    elseif not icon.x then
      DrawIcon(icon, x + 12, scale * 0.85, 0)
      AnimateIcon(icon, x, scale, 1, 0.2)
    elseif icon.x ~= x or icon.scale ~= scale or icon.opacity ~= 1 then
      AnimateIcon(icon, x, scale, 1, 0.2)
    end
    icon:Show()
  end
end

local function CreateIcon(parent)
  local icon = CreateFrame("Frame", nil, parent)
  icon:SetSize(SIZE, SIZE)
  local backdrop = icon:CreateTexture(nil, "BACKGROUND")
  backdrop:SetAllPoints()
  backdrop:SetColorTexture(0.025, 0.03, 0.04, 1)
  local texture = icon:CreateTexture(nil, "ARTWORK")
  texture:SetPoint("TOPLEFT", 1, -1)
  texture:SetPoint("BOTTOMRIGHT", -1, 1)
  texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon.texture = texture
  local timer = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
  timer:SetAllPoints(texture)
  timer:SetDrawEdge(false)
  timer:SetDrawBling(false)
  timer:SetHideCountdownNumbers(false)
  if timer.SetSwipeColor then timer:SetSwipeColor(0, 0, 0, 0.62) end
  icon.timer = timer

  local trim = CreateFrame("Frame", nil, icon)
  trim:SetAllPoints()
  trim:SetFrameLevel(timer:GetFrameLevel() + 1)
  ns.AddBorder(trim, 1, 0.38, 0.42, 0.47, 0.9)
  local glint = trim:CreateTexture(nil, "OVERLAY")
  glint:SetPoint("TOPLEFT", 1, -1)
  glint:SetPoint("TOPRIGHT", -1, -1)
  glint:SetHeight(1)
  glint:SetColorTexture(1, 1, 1, 0.18)

  local warning = CreateFrame("Frame", nil, trim)
  warning:SetAllPoints()
  ns.AddBorder(warning, 3, 1, 0.32, 0.08, 1)
  local flash = warning:CreateAnimationGroup()
  for i = 1, 2 do
    local pulse = flash:CreateAnimation("Alpha")
    pulse:SetFromAlpha(1)
    pulse:SetToAlpha(0.15)
    pulse:SetDuration(0.35)
    pulse:SetOrder(i)
  end
  flash:SetScript("OnFinished", function() warning:Hide() end)
  warning.flash = flash
  warning:Hide()
  icon.warning = warning

  return icon
end

local centerAlert, centerPending
local ShowPendingCenter
local centerMoving

local function PlaceCenter()
  if not centerAnchor or centerMoving then return end
  local config = ns.KeyCooldowns_GetConfig()
  local position = config and config.centerPosition
  centerAnchor:ClearAllPoints()
  if position then
    centerAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
      position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
  else
    centerAnchor:SetPoint("CENTER", UIParent, "TOP", 0, -UIParent:GetHeight() * 0.25)
  end
end

local function StopCenterDrag()
  if not centerMoving then return end
  centerMoving = false
  centerAnchor:StopMovingOrSizing()
  centerAnchor:SetUserPlaced(false)
  local config = ns.KeyCooldowns_GetConfig()
  local x, y = centerAnchor:GetCenter()
  if config and x and y then
    config.centerPosition = { x = x / UIParent:GetWidth(), y = y / UIParent:GetHeight() }
  end
end

local function LayoutCenter()
  if not centerAnchor then return end
  local config = ns.KeyCooldowns_GetConfig()
  local unlocked = config and not config.centerLocked
  if not unlocked then StopCenterDrag() end
  centerAnchor:EnableMouse(not not unlocked)
  local showing = centerAlert and centerAlert.active
  centerPlaceholder:SetShown(not not unlocked and not showing)
  centerAnchor:SetShown(not not (showing or unlocked))
end

function ns.KeyCooldowns_ApplyCenterSettings()
  if not centerAnchor then return end
  StopCenterDrag()
  PlaceCenter()
  LayoutCenter()
end

local function InitCenter()
  centerAnchor = CreateFrame("Frame", nil, UIParent)
  centerAnchor:SetSize(84, 84)
  centerAnchor:SetFrameStrata("TOOLTIP")
  centerAnchor:SetMovable(true)
  centerAnchor:SetClampedToScreen(true)
  centerAnchor:RegisterForDrag("LeftButton")
  centerAnchor:SetScript("OnDragStart", function()
    local config = ns.KeyCooldowns_GetConfig()
    if config and not config.centerLocked then
      centerMoving = true
      centerAnchor:StartMoving()
    end
  end)
  centerAnchor:SetScript("OnDragStop", StopCenterDrag)
  centerAnchor:SetScript("OnHide", StopCenterDrag)
  centerPlaceholder = CreateFrame("Frame", nil, centerAnchor)
  centerPlaceholder:SetAllPoints()
  local bg = centerPlaceholder:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.9)
  ns.AddBorder(centerPlaceholder, 1, 0.56, 0.64, 0.72, 0.8)
  local label = centerPlaceholder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetText("冷却就绪提示\n拖动定位")
  ns.KeyCooldowns_ApplyCenterSettings()
end

local function CreateCenterAlert()
  local alert = CreateFrame("Frame", nil, centerAnchor)
  alert:SetSize(72, 72)
  alert:SetPoint("CENTER", centerAnchor, "CENTER")

  local shadow = alert:CreateTexture(nil, "BACKGROUND", nil, -2)
  shadow:SetPoint("TOPLEFT", -3, 3)
  shadow:SetPoint("BOTTOMRIGHT", 3, -3)
  shadow:SetColorTexture(0, 0, 0, 0.20)
  local plate = alert:CreateTexture(nil, "BACKGROUND")
  plate:SetAllPoints()
  plate:SetColorTexture(0.035, 0.045, 0.06, 0.94)
  ns.AddBorder(alert, 1, 0.62, 0.69, 0.76, 0.7)

  local texture = alert:CreateTexture(nil, "ARTWORK")
  texture:SetPoint("TOPLEFT", 4, -4)
  texture:SetPoint("BOTTOMRIGHT", -4, 4)
  texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  alert.texture = texture

  local accent = alert:CreateTexture(nil, "OVERLAY")
  accent:SetSize(22, 2)
  accent:SetPoint("BOTTOM", 0, 1)
  alert.accent = accent

  local badge = CreateFrame("Frame", nil, alert)
  badge:SetSize(25, 17)
  badge:SetPoint("BOTTOMRIGHT", -4, 4)
  badge:SetFrameLevel(alert:GetFrameLevel() + 2)
  local background = badge:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0.025, 0.035, 0.05, 0.92)
  ns.AddBorder(badge, 1, 0.58, 0.65, 0.72, 0.65)
  local count = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  count:SetPoint("CENTER")
  badge.count = count
  badge:Hide()
  alert.badge = badge

  local motion = alert:CreateAnimationGroup()
  local grow = motion:CreateAnimation("Scale")
  grow:SetScaleFrom(0.86, 0.86)
  grow:SetScaleTo(1, 1)
  grow:SetSmoothing("OUT")
  grow:SetDuration(0.18)
  grow:SetOrder(1)
  local fadeIn = motion:CreateAnimation("Alpha")
  fadeIn:SetFromAlpha(0)
  fadeIn:SetToAlpha(1)
  fadeIn:SetSmoothing("OUT")
  fadeIn:SetDuration(0.18)
  fadeIn:SetOrder(1)
  local fade = motion:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetSmoothing("IN_OUT")
  fade:SetOrder(2)
  alert.fade = fade
  motion:SetScript("OnFinished", function()
    alert.active = false
    alert:Hide()
    if not ShowPendingCenter() then LayoutCenter() end
  end)
  alert.motion = motion
  alert:Hide()
  return alert
end

ShowPendingCenter = function()
  if not centerPending or not centerPending.ready or (centerAlert and centerAlert.active) then return false end
  local batch = centerPending
  centerPending = nil
  centerAlert = centerAlert or CreateCenterAlert()
  local alert = centerAlert
  alert.texture:SetTexture(batch.texture)
  local color = COLORS[batch.priority] or COLORS[1]
  alert.accent:SetColorTexture(color[1], color[2], color[3], 0.85)
  alert.badge:SetShown(batch.count > 1)
  if batch.count > 1 then
    alert.badge.count:SetFormattedText("+%d", batch.count - 1)
  end
  local config = ns.KeyCooldowns_GetConfig()
  local duration = config and config.centerDuration or 2.5
  local fadeDuration = math.min(0.45, duration * 0.4)
  alert.fade:SetStartDelay(math.max(0, duration - 0.18 - fadeDuration))
  alert.fade:SetDuration(fadeDuration)
  alert.active = true
  LayoutCenter()
  alert:Show()
  alert.motion:Play()
  return true
end

local function PlayCenter(texture, priority)
  priority = priority or 1
  if centerPending then
    centerPending.count = centerPending.count + 1
    if priority < centerPending.priority then
      centerPending.texture = texture
      centerPending.priority = priority
    end
    return
  end
  local batch = { texture = texture, priority = priority, count = 1 }
  centerPending = batch
  C_Timer.After(0.18, function()
    if centerPending ~= batch then return end
    batch.ready = true
    ShowPendingCenter()
  end)
end

local function ClearCenter()
  centerPending = nil
  if centerAlert then
    centerAlert.active = false
    centerAlert.motion:Stop()
    centerAlert:Hide()
  end
  LayoutCenter()
end

local function Finish(icon)
  if not icon.active then return end
  icon.warning.flash:Stop()
  icon.warning:Hide()
  icon.lastBlocked = nil
  icon.active = false
  icon.seconds = nil
  if icon.x then
    icon.exiting = true
    AnimateIcon(icon, icon.x - 10, icon.scale * 0.65, 0, 0.30, true)
  end
  PlayCenter(icon.entry.texture, icon.row.priority)
  QueueVoice(icon.entry)
end

local function AcquireIcon(row)
  local icon = table.remove(row.pool)
  if icon then return icon end
  icon = CreateIcon(row)
  icon.row = row
  icon.timer:HookScript("OnCooldownDone", function()
    if not icon.updating then
      Finish(icon)
      SortRow(row)
      LayoutGroup()
    end
  end)
  return icon
end

local function ReleaseIcon(icon)
  icon.active, icon.exiting, icon.seconds, icon.x = false, false, nil, nil
  icon.warning.flash:Stop()
  icon.warning:Hide()
  icon.lastBlocked = nil
  icon.timer:Clear()
  StopIconMotion(icon)
  icon:Hide()
  table.insert(icon.row.pool, icon)
end

local function SetRow(row, entries)
  local previous = {}
  for _, icon in ipairs(row.icons) do previous[icon.entry.id] = icon end
  local icons = {}
  for order, entry in ipairs(entries) do
    local icon = previous[entry.id]
    if icon then
      previous[entry.id] = nil
      if entry.spellID ~= icon.entry.spellID or entry.chargeSpellID ~= icon.entry.chargeSpellID
        or entry.baseSpellID ~= icon.entry.baseSpellID or entry.itemID ~= icon.entry.itemID
        or entry.slot ~= icon.entry.slot then
        ReleaseIcon(icon)
        icon = nil
      end
    end
    icon = icon or AcquireIcon(row)
    icon.entry = entry
    icon.order = order
    icon.texture:SetTexture(entry.texture)
    icons[#icons + 1] = icon
  end
  for _, icon in pairs(previous) do ReleaseIcon(icon) end
  row.icons = icons
end

local function UpdateTimers(rebuilding)
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row.icons) do
      local before = icon.active
      icon.updating = true
      local active, seconds = P.SetKeyCooldown(icon.timer, icon.entry)
      icon.updating = false
      if not rebuilding and before and active == false then
        Finish(icon)
      elseif active then
        if icon.exiting then StopIconMotion(icon) end
        icon.active, icon.exiting = true, false
        icon.seconds = seconds
        icon.secondsReadAt = GetTime()
      else
        icon.active = false
        icon.seconds = nil
        icon.warning.flash:Stop()
        icon.warning:Hide()
        icon.lastBlocked = nil
        if rebuilding or active == nil then icon.exiting = false end
      end
    end
    SortRow(row, rebuilding)
  end
  LayoutGroup()
end

local function NotifyBlockedSpell(spellID, alreadyCooling)
  local config = ns.KeyCooldowns_GetConfig()
  if not config or not config.enabled then return end
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row.icons) do
      local entry = icon.entry
      if not entry.slot and (entry.spellID == spellID or entry.chargeSpellID == spellID
        or entry.baseSpellID == spellID) then
        local now = GetTime()
        if icon.lastBlocked and now - icon.lastBlocked < 1 then return end
        -- A post-hook also runs after successful casts. Use the state from
        -- before the attempt to distinguish a skill already in the queue.
        if alreadyCooling and (not icon.active or (icon.seconds and icon.secondsReadAt
          and now >= icon.secondsReadAt + icon.seconds)) then return end
        local active, seconds = P.ReadBlockedKeyCooldown(entry)
        if active ~= true then return end
        if not icon.active then UpdateTimers(false) end
        if not icon.active then return end

        icon.lastBlocked = now
        icon.warning.flash:Stop()
        icon.warning:Show()
        icon.warning.flash:Play()
        if P.Supports.CooldownVoice and config.voice and IsVoiceEntryEnabled(config, entry)
          and (not lastBlockedVoice or now - lastBlockedVoice >= 2) then
          lastBlockedVoice = now
          local message = seconds and seconds > 0 and ("还剩 " .. math.ceil(seconds) .. " 秒") or "冷却中"
          local ok, detail = P.SpeakCooldown((entry.name or "技能") .. "，" .. message, config.voiceRate)
          if not ok and not voiceErrorReported then ns.Print("冷却语音不可用：" .. detail) end
          voiceErrorReported = not ok
        end
        return
      end
    end
  end
end

function ns.KeyCooldowns_ApplyBackgroundOpacity()
  local config = ns.KeyCooldowns_GetConfig()
  if not bar or not config then return end
  local alpha = config.backgroundOpacity / 100
  bar.background:SetAlpha(alpha)
  for _, row in ipairs(rows) do row.background:SetAlpha(alpha) end
end

function ns.KeyCooldowns_Refresh()
  if not bar then return end
  ns.KeyCooldowns_ApplyBackgroundOpacity()
  LayoutCenter()
  PlaceCenter()
  PlaceGroup()
  local config = ns.KeyCooldowns_GetConfig()
  voiceLayout = config and P.ReadKeyCooldownLayout()
  local layout = config and config.enabled and voiceLayout
  local count = 0
  for i, row in ipairs(rows) do
    SetRow(row, layout and layout[i] or {})
    count = count + #row.icons
  end
  if count == 0 then voiceEntries = {}; ClearCenter() end
  UpdateTimers(true)
  ns.Controls_Refresh()
  ns.Options_Refresh()
end

function ns.KeyCooldowns_TestVoice()
  local test = {}
  voiceTest = test
  local config = ns.KeyCooldowns_GetConfig()
  local ok, detail = P.SpeakCooldown("技能已就绪", config and config.voiceRate)
  if ok then
    ns.Print("已提交语音测试：" .. detail)
    C_Timer.After(5, function()
      if voiceTest ~= test then return end
      voiceTest = nil
      ns.Print("未收到语音播放开始事件，请检查游戏的文字转语音设置。")
    end)
  else
    voiceTest = nil
    ns.Print("语音测试失败：" .. detail)
  end
end

function ns.KeyCooldowns_CreatePreview(parent)
  local preview = CreateIcon(parent)
  preview.texture:SetTexture(136116)
  preview.timer:HookScript("OnCooldownDone", function()
    if not preview.playing or not preview:IsVisible() then return end
    preview.playing = false
    PlayCenter(preview.texture:GetTexture())
    local config = ns.KeyCooldowns_GetConfig()
    if P.Supports.CooldownVoice and config and config.voice then
      ns.KeyCooldowns_TestVoice()
    end
  end)
  preview:SetScript("OnHide", function()
    preview.playing = false
    preview.timer:Clear()
  end)
  return preview
end

function ns.KeyCooldowns_PlayPreview(preview)
  preview.playing = false
  preview.timer:Clear()
  preview.playing = true
  preview.timer:SetCooldown(GetTime(), 1)
end

function ns.KeyCooldowns_Init()
  InitCenter()
  bar = CreateFrame("Frame", nil, UIParent)
  bar:SetSize(158, 3 * ROW_HEIGHT + 2 * ROW_GAP + 2 * GROUP_PADDING)
  bar:SetMovable(true)
  bar:SetClampedToScreen(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function()
    local config = ns.KeyCooldowns_GetConfig()
    if config and config.enabled and not config.locked then
      groupMoving = true
      bar:StartMoving()
    end
  end)
  bar:SetScript("OnDragStop", StopGroupDrag)
  bar:SetScript("OnHide", StopGroupDrag)
  PlaceGroup()
  bar:Hide()

  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.035, 0.045, 0.06, 1)
  bar.background = bg
  ns.AddBorder(bar, 1, 0.30, 0.34, 0.40, 0.9)

  groupGrip = CreateFrame("Frame", nil, bar)
  groupGrip:SetSize(GRIP_WIDTH, GRIP_HEIGHT)
  groupGrip:SetPoint("TOP", 0, -GROUP_PADDING)

  local dragLabel = groupGrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dragLabel:SetPoint("LEFT", 8, 0)
  dragLabel:SetText("拖动冷却组")
  dragLabel:SetTextColor(0.77, 0.81, 0.88)

  local opacityLabel = groupGrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  opacityLabel:SetPoint("LEFT", dragLabel, "RIGHT", 14, 0)
  opacityLabel:SetText("背景不透明度 (%)")

  local input = CreateFrame("EditBox", nil, groupGrip, "InputBoxTemplate")
  input:SetSize(36, 24)
  input:SetPoint("LEFT", opacityLabel, "RIGHT", 10, 0)
  local confirm = CreateFrame("Button", nil, groupGrip, "UIPanelButtonTemplate")
  confirm:SetSize(46, 24)
  confirm:SetPoint("LEFT", input, "RIGHT", 8, 0)
  local refreshOpacity = ns.Options_BindCooldownBackgroundInput(input, confirm)
  groupGrip:SetScript("OnShow", refreshOpacity)
  groupGrip:SetScript("OnHide", function() input:ClearFocus() end)

  for i, color in ipairs(COLORS) do
    local row = CreateFrame("Frame", nil, bar)
    row:SetSize(SIZE + 2 * PADDING + ACCENT_WIDTH, ROW_HEIGHT)
    row.contentWidth = row:GetWidth()
    row.priority = i

    local fill = row:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(color[1] * 0.16, color[2] * 0.16, color[3] * 0.16,
      75 / DEFAULT_BACKGROUND_OPACITY)
    row.background = fill
    ns.AddBorder(row, 1, color[1], color[2], color[3], 0.62)
    local accent = row:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("BOTTOMLEFT", 1, 1)
    accent:SetWidth(ACCENT_WIDTH - 1)
    accent:SetColorTexture(color[1], color[2], color[3], 0.95)

    local hint = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("CENTER")
    hint:SetText("· · ·")
    hint:SetTextColor(color[1], color[2], color[3], 0.8)
    row.emptyHint = hint
    row.icons, row.pool = {}, {}
    rows[i] = row
  end

  local pending, rebuild = false, false
  local function ScheduleRefresh(layoutChanged)
    rebuild = rebuild or layoutChanged
    if pending then return end
    pending = true
    C_Timer.After(0, function()
      local refresh = rebuild
      pending, rebuild = false, false
      if refresh then ns.KeyCooldowns_Refresh() else UpdateTimers(false) end
    end)
  end
  local rebuildEvents = {}
  for _, event in ipairs(P.KeyCooldownEvents.rebuild) do
    rebuildEvents[event] = true
    bar:RegisterEvent(event)
  end
  for _, event in ipairs(P.KeyCooldownEvents.update) do bar:RegisterEvent(event) end
  local failureEvents = {}
  for _, event in ipairs(P.KeyCooldownFailureEvents or {}) do
    failureEvents[event] = true
    bar:RegisterUnitEvent(event, "player")
  end
  bar:RegisterEvent("DISPLAY_SIZE_CHANGED")
  local voiceEvents = P.CooldownVoiceEvents
  if P.Supports.CooldownVoice and voiceEvents then
    bar:RegisterEvent(voiceEvents.started)
    bar:RegisterEvent(voiceEvents.failed)
  end
  bar:SetScript("OnEvent", function(_, event, ...)
    if failureEvents[event] then
      local spellID = P.FailedKeyCooldownSpell(...)
      if spellID then NotifyBlockedSpell(spellID) end
      return
    end
    if voiceEvents and (event == voiceEvents.started or event == voiceEvents.failed) then
      local _, status = ...
      if voiceTest then
        voiceTest = nil
        if event == voiceEvents.started then
          ns.Print("客户端已开始播放测试语音。")
        else
          ns.Print("客户端语音播放失败：" .. P.CooldownVoiceError(status))
        end
      end
      return
    end
    ScheduleRefresh(rebuildEvents[event] or event == "DISPLAY_SIZE_CHANGED")
  end)
  P.ObserveKeyCooldownLayout(bar, function() ScheduleRefresh(true) end)
  if P.ObserveKeyCooldownAttempts then
    P.ObserveKeyCooldownAttempts(function(spellID) NotifyBlockedSpell(spellID, true) end)
  end
  ScheduleRefresh(true)
end
