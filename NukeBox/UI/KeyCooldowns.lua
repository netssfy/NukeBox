local addonName, ns = ...

local P = ns.Platform
local SIZE, GAP, PADDING = 36, 6, 4
local COLORS = { { 0.94, 0.28, 0.28 }, { 0.27, 0.58, 1 }, { 0.29, 0.80, 0.42 } }
local bar, centerAnchor, centerPlaceholder
local rows = {}
local voiceNames = {}
local voicePending = false
local voiceErrorReported = false
local voiceTest

function ns.KeyCooldowns_GetConfig()
  local key = P.CharacterKey()
  if not key then return nil end
  local characters = NukeBoxDB.cooldowns.characters
  if not characters[key] then
    characters[key] = { enabled = true, voice = true }
  end
  local config = characters[key]
  if config.voice == nil then config.voice = true end
  if config.locked == nil then config.locked = true end
  if config.centerLocked == nil then config.centerLocked = true end
  if config.centerDuration == nil then config.centerDuration = 2.5 end
  config.positions = config.positions or {}
  return config
end

local function QueueVoice(name)
  local config = ns.KeyCooldowns_GetConfig()
  if not P.Supports.CooldownVoice or not config or not config.voice then return end
  voiceNames[#voiceNames + 1] = name or "技能"
  if voicePending then return end
  voicePending = true
  C_Timer.After(0.22, function()
    voicePending = false
    local names = voiceNames
    voiceNames = {}
    local current = ns.KeyCooldowns_GetConfig()
    if current and current.enabled and current.voice and #names > 0 then
      local ok, detail = P.SpeakCooldown(table.concat(names, "、") .. "，已就绪")
      if not ok and not voiceErrorReported then
        ns.Print("冷却语音不可用：" .. detail)
      end
      voiceErrorReported = not ok
    end
  end)
end

local function PlaceRow(row, position)
  if row.moving then return end
  row:ClearAllPoints()
  if position then
    row:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
      position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
  else
    row:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -(row.index - 1) * (SIZE + 2 * PADDING + GAP))
  end
end

local function StopRowDrag(row)
  if not row.moving then return end
  row:StopMovingOrSizing()
  row.moving = false
  local config = ns.KeyCooldowns_GetConfig()
  local x, y = row:GetLeft(), row:GetBottom()
  if config and x and y then
    config.positions[row.index] = { x = x / UIParent:GetWidth(), y = y / UIParent:GetHeight() }
    PlaceRow(row, config.positions[row.index])
  end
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
  local width = math.max(1, bar:GetWidth() - 2 * PADDING)
  local iconsWidth = math.max(SIZE, #visible * (SIZE + GAP) - GAP)
  local scale = math.min(1, width / iconsWidth)
  local rowWidth = 2 * PADDING + iconsWidth * scale
  if exiting then rowWidth = math.max(rowWidth, row:GetWidth()) end
  row:SetWidth(rowWidth)
  row:SetShown(#visible > 0 or exiting or row.unlocked)
  for i, icon in ipairs(visible) do
    local x = PADDING + ((i - 1) * (SIZE + GAP) + SIZE / 2) * scale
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
  local texture = icon:CreateTexture(nil, "ARTWORK")
  texture:SetAllPoints()
  texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon.texture = texture
  local timer = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
  timer:SetAllPoints()
  timer:SetDrawEdge(false)
  timer:SetDrawBling(false)
  timer:SetHideCountdownNumbers(false)
  icon.timer = timer

  return icon
end

local centerIcons, centerPool = {}, {}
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
    centerAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, 75)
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
  centerAnchor:SetWidth(math.max(84, #centerIcons * 96 - 12))
  centerPlaceholder:SetShown(not not unlocked and #centerIcons == 0)
  centerAnchor:SetShown(#centerIcons > 0 or not not unlocked)
  for i, alert in ipairs(centerIcons) do
    alert:ClearAllPoints()
    alert:SetPoint("CENTER", centerAnchor, "CENTER", (i - (#centerIcons + 1) / 2) * 96, 0)
  end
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
  ns.AddBorder(centerPlaceholder, 2, 1, 0.79, 0.34)
  local label = centerPlaceholder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetText("中央通知\n拖动定位")
  ns.KeyCooldowns_ApplyCenterSettings()
end

local function CreateCenterAlert()
  local alert = CreateFrame("Frame", nil, centerAnchor)
  alert:SetSize(80, 80)
  alert.texture = alert:CreateTexture(nil, "ARTWORK")
  alert.texture:SetAllPoints()
  alert.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  ns.AddBorder(alert, 3, 1, 0.79, 0.34)
  local motion = alert:CreateAnimationGroup()
  local grow = motion:CreateAnimation("Scale")
  grow:SetScaleFrom(0.65, 0.65)
  grow:SetScaleTo(1.12, 1.12)
  grow:SetSmoothing("OUT")
  grow:SetDuration(0.18)
  local fade = motion:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  alert.fade = fade
  motion:SetScript("OnFinished", function()
    alert:Hide()
    for i, current in ipairs(centerIcons) do
      if current == alert then table.remove(centerIcons, i); break end
    end
    centerPool[#centerPool + 1] = alert
    LayoutCenter()
  end)
  alert.motion = motion
  return alert
end

local function PlayCenter(texture)
  local alert = table.remove(centerPool) or CreateCenterAlert()
  alert.texture:SetTexture(texture)
  local config = ns.KeyCooldowns_GetConfig()
  local duration = config and config.centerDuration or 2.5
  local fadeDuration = math.min(0.45, duration * 0.4)
  alert.fade:SetStartDelay(duration - fadeDuration)
  alert.fade:SetDuration(fadeDuration)
  centerIcons[#centerIcons + 1] = alert
  LayoutCenter()
  alert:Show()
  alert.motion:Play()
end

local function ClearCenter()
  for _, alert in ipairs(centerIcons) do
    alert.motion:Stop()
    alert:Hide()
    centerPool[#centerPool + 1] = alert
  end
  centerIcons = {}
  LayoutCenter()
end

local function Finish(icon)
  if not icon.active then return end
  icon.active = false
  icon.seconds = nil
  if icon.x then
    icon.exiting = true
    AnimateIcon(icon, icon.x - 10, icon.scale * 0.65, 0, 0.30, true)
  end
  PlayCenter(icon.entry.texture)
  QueueVoice(icon.entry.name)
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
    end
  end)
  return icon
end

local function ReleaseIcon(icon)
  icon.active, icon.exiting, icon.seconds, icon.x = false, false, nil, nil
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
      if entry.spellID ~= icon.entry.spellID or entry.itemID ~= icon.entry.itemID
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
      else
        icon.active = false
        icon.seconds = nil
        if rebuilding or active == nil then icon.exiting = false end
      end
    end
    SortRow(row, rebuilding)
  end
end

function ns.KeyCooldowns_Refresh()
  if not bar then return end
  LayoutCenter()
  PlaceCenter()
  bar:SetWidth(math.min(740, UIParent:GetWidth() - 32))
  local config = ns.KeyCooldowns_GetConfig()
  local layout = config and config.enabled and P.ReadKeyCooldownLayout()
  local count = 0
  for i, row in ipairs(rows) do
    SetRow(row, layout and layout[i] or {})
    count = count + #row.icons
    local movable = config and config.enabled and not config.locked
    if not movable then StopRowDrag(row) end
    row.unlocked = not not movable
    row.handle:EnableMouse(row.unlocked)
    PlaceRow(row, config and config.positions[i])
  end
  if count == 0 then voiceNames = {}; ClearCenter() end
  bar:SetShown(count > 0 or not not (config and config.enabled and not config.locked))
  UpdateTimers(true)
  ns.Controls_Refresh()
end

function ns.KeyCooldowns_TestVoice()
  local test = {}
  voiceTest = test
  local ok, detail = P.SpeakCooldown("技能已就绪")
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
  bar:SetPoint("BOTTOM", 0, 180)
  bar:SetSize(500, 3 * (SIZE + 2 * PADDING + GAP))
  bar:Hide()
  for i, color in ipairs(COLORS) do
    local row = CreateFrame("Frame", nil, bar)
    row.index = i
    row:SetSize(SIZE + 2 * PADDING, SIZE + 2 * PADDING)
    row:SetMovable(true)
    row:SetClampedToScreen(true)
    PlaceRow(row)

    local handle = CreateFrame("Button", nil, row)
    handle:SetAllPoints()
    handle:EnableMouse(false)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
      row.moving = true
      row:StartMoving()
    end)
    handle:SetScript("OnDragStop", function() StopRowDrag(row) end)
    row:SetScript("OnHide", StopRowDrag)
    ns.AddBorder(row, 2, color[1], color[2], color[3])
    handle:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    row.handle = handle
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
  bar:RegisterEvent("DISPLAY_SIZE_CHANGED")
  local voiceEvents = P.CooldownVoiceEvents
  if P.Supports.CooldownVoice and voiceEvents then
    bar:RegisterEvent(voiceEvents.started)
    bar:RegisterEvent(voiceEvents.failed)
  end
  bar:SetScript("OnEvent", function(_, event, _utteranceID, status)
    if voiceEvents and (event == voiceEvents.started or event == voiceEvents.failed) then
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
  ScheduleRefresh(true)
end
