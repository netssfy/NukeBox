local addonName, ns = ...

local P = ns.Platform
local ICON_SIZE, GAP = 38, 5
local bar
local icons = {}
ns.KeyCooldowns_MaxSpells = 12
ns.KeyCooldowns_Styles = {
  { key = "none", label = "仅倒数" },
  { key = "pulse", label = "图标脉冲" },
  { key = "border", label = "金色闪边" },
  { key = "center", label = "中央弹出" },
}

function ns.KeyCooldowns_GetConfig()
  local key = P.CharacterKey()
  if not key then return nil end
  local characters = NukeBoxDB.cooldowns.characters
  if not characters[key] then
    characters[key] = { enabled = true, spells = {}, finishStyle = "none" }
  end
  return characters[key]
end

function ns.KeyCooldowns_Add(text)
  local config = ns.KeyCooldowns_GetConfig()
  if not config then return "角色数据尚未就绪。" end
  local input = text:match("^%s*(.-)%s*$")
  if input == "" then return "请输入技能名或技能 ID。" end
  if input:match("^%d+$") then
    input = tonumber(input)
    if not input or input < 1 or input > 2147483647 then return "技能 ID 无效。" end
  end
  local id = P.ResolveKeySpell(input)
  if not id then return "请输入当前角色已学会的主动技能。" end
  for _, saved in ipairs(config.spells) do
    if saved == id then return "该技能已在列表中。" end
  end
  if #config.spells >= ns.KeyCooldowns_MaxSpells then return "关键技能列表已满。" end
  table.insert(config.spells, id)
  ns.KeyCooldowns_Refresh()
end

local function CreateEffect(parent, style)
  local effect = CreateFrame("Frame", nil, parent)
  if style == "center" then
    effect:SetSize(84, 84)
    effect:SetPoint("CENTER", UIParent, "CENTER", 0, 66)
    effect:SetFrameStrata("TOOLTIP")
  elseif style == "border" then
    effect:SetPoint("TOPLEFT", parent, "TOPLEFT", -3, 3)
    effect:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 3, -3)
  else
    effect:SetAllPoints()
  end
  effect:EnableMouse(false)
  if style == "border" then
    ns.AddBorder(effect, 3, 1, 0.78, 0.24)
  else
    local texture = effect:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    effect.texture = texture
    if style == "center" then ns.AddBorder(effect, 2, 1, 0.78, 0.24) end
  end
  local motion = effect:CreateAnimationGroup()
  local fade = motion:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetStartDelay(style == "pulse" and 0 or 0.18)
  fade:SetDuration(style == "center" and 0.48 or 0.38)
  if style ~= "border" then
    local scale = motion:CreateAnimation("Scale")
    local from, to = 1, 1.55
    if style == "center" then from, to = 0.72, 1.08 end
    scale:SetScaleFrom(from, from)
    scale:SetScaleTo(to, to)
    scale:SetSmoothing("OUT")
    scale:SetDuration(style == "center" and 0.24 or 0.38)
  end
  motion:SetScript("OnFinished", function() effect:Hide() end)
  effect.motion = motion
  effect:Hide()
  return effect
end

local function StopEffect(owner)
  local effect = owner.finishEffect
  if effect then
    effect.motion:Stop()
    effect:Hide()
  end
end

local function PlayFinish(icon, sharedOwner, style)
  if style ~= "pulse" and style ~= "border" and style ~= "center" then return end
  local owner = style == "center" and sharedOwner or icon
  StopEffect(owner)
  local effect = owner.finishEffect
  if not effect or effect.style ~= style then
    owner.effects = owner.effects or {}
    effect = owner.effects[style] or CreateEffect(owner, style)
    effect.style = style
    owner.effects[style] = effect
    owner.finishEffect = effect
  end
  if effect.texture then effect.texture:SetTexture(icon.textureID) end
  effect:Show()
  effect.motion:Play()
end

local function CreateIcon(parent)
  local icon = CreateFrame("Frame", nil, parent)
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon.texture = icon:CreateTexture(nil, "ARTWORK")
  icon.texture:SetAllPoints()
  icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local timer = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
  timer:SetAllPoints()
  timer:SetDrawEdge(false)
  timer:SetDrawBling(false)
  timer:SetHideCountdownNumbers(false)
  icon.timer = timer
  return icon
end

local function CreateBarIcon(index)
  local icon = CreateIcon(bar)
  icon:SetPoint("LEFT", bar, "LEFT", (index - 1) * (ICON_SIZE + GAP), 0)
  icon.timer:HookScript("OnCooldownDone", function()
    if not icon.castID or not icon:IsVisible() then return end
    local config = ns.KeyCooldowns_GetConfig()
    if config and config.enabled then PlayFinish(icon, bar, config.finishStyle) end
  end)
  return icon
end

function ns.KeyCooldowns_CreatePreview(parent)
  local preview = CreateIcon(parent)
  preview:SetSize(32, 32)
  preview.textureID = 136116
  preview.texture:SetTexture(preview.textureID)
  preview.timer:HookScript("OnCooldownDone", function()
    local style = preview.finishStyle
    preview.finishStyle = nil
    if preview:IsVisible() then PlayFinish(preview, parent, style) end
  end)
  preview:SetScript("OnHide", function()
    preview.finishStyle = nil
    preview.timer:Clear()
    StopEffect(preview)
    StopEffect(parent)
  end)
  return preview
end

function ns.KeyCooldowns_PlayPreview(preview, style)
  preview.finishStyle = nil
  preview.timer:Clear()
  StopEffect(preview)
  StopEffect(preview:GetParent())
  preview.finishStyle = style
  preview.timer:SetCooldown(GetTime(), 1)
end

local function UpdateTimers()
  for _, icon in ipairs(icons) do
    if icon.castID then P.SetKeySpellCooldown(icon.timer, icon.castID) end
  end
end

function ns.KeyCooldowns_Refresh()
  local config = ns.KeyCooldowns_GetConfig()
  local count = 0
  if config and config.enabled then
    for _, id in ipairs(config.spells) do
      local _, texture, castID = P.KeySpellInfo(id)
      if castID and texture then
        count = count + 1
        local icon = icons[count] or CreateBarIcon(count)
        icons[count] = icon
        if icon.castID ~= castID then
          icon.castID = nil
          icon.timer:Clear()
          StopEffect(icon)
        end
        icon.castID = castID
        icon.textureID = texture
        icon.texture:SetTexture(texture)
        icon:Show()
      end
    end
  end
  for i = count + 1, #icons do
    local icon = icons[i]
    icon.castID = nil
    icon.timer:Clear()
    StopEffect(icon)
    icon:Hide()
  end
  UpdateTimers()
  if count > 0 then bar:SetWidth(count * (ICON_SIZE + GAP) - GAP) end
  if count == 0 then StopEffect(bar) end
  bar:SetShown(count > 0)
  ns.Controls_Refresh()
end

function ns.KeyCooldowns_Init()
  bar = CreateFrame("Frame", nil, UIParent)
  bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
  bar:SetHeight(ICON_SIZE)
  bar:Hide()
  for _, event in ipairs(P.KeyCooldownEvents.rebuild) do bar:RegisterEvent(event) end
  for _, event in ipairs(P.KeyCooldownEvents.update) do bar:RegisterEvent(event) end
  bar:SetScript("OnEvent", function(_, event)
    for _, rebuildEvent in ipairs(P.KeyCooldownEvents.rebuild) do
      if event == rebuildEvent then
        ns.KeyCooldowns_Refresh()
        ns.Options_RefreshKeyCooldowns()
        return
      end
    end
    UpdateTimers()
  end)
  ns.KeyCooldowns_Refresh()
end
