local addonName, ns = ...

local P = ns.Platform

-- The overlay never anchors to a timer frame: a protected child's anchors
-- would otherwise prevent the timer panel from laying out during combat.
function ns.BGAnnounce_Create(owner)
  local root
  local slots = {}
  local ownerLeft, ownerBottom, ownerWidth, ownerHeight, ownerScale
  local function Sync()
    if not P.Supports.BGAnnounce or InCombatLockdown() then return end
    ownerLeft, ownerBottom, ownerWidth, ownerHeight = owner:GetRect()
    ownerScale = owner:GetEffectiveScale()
    if not root then
      root = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
      root:SetFrameStrata(owner:GetFrameStrata())
      root:SetFrameLevel(owner:GetFrameLevel() + 5)
      RegisterStateDriver(root, "visibility", "[combat] hide; show")
    end
    for _, slot in pairs(slots) do
      local target = slot.target
      local left, bottom, width, height
      if slot.message and owner:IsVisible() and target:IsVisible() then
        left, bottom, width, height = target:GetRect()
      end
      local button = slot.button
      if left and bottom and width and height and width > 0 and height > 0 then
        if not button then
          local template = slot.shortcut and "SecureActionButtonTemplate"
            or "UIPanelButtonTemplate,SecureActionButtonTemplate"
          button = CreateFrame("Button", nil, root, template)
          if not slot.shortcut then button:SetText("发送") end
          slot.button = button
        end
        local scale = target:GetEffectiveScale() / UIParent:GetEffectiveScale()
        left, bottom, width, height = left * scale, bottom * scale, width * scale, height * scale
        if slot.left ~= left or slot.bottom ~= bottom or slot.width ~= width or slot.height ~= height then
          button:ClearAllPoints()
          button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
          button:SetSize(width, height)
          slot.left, slot.bottom, slot.width, slot.height = left, bottom, width, height
        end
        if slot.configured ~= slot.message then
          P.ConfigureBGAnnounceButton(button, slot.shortcut, slot.message)
          slot.configured = slot.message
        end
        if not button:IsShown() then button:Show() end
      elseif button and button:IsShown() then
        button:Hide()
      end
    end
  end

  local overlay = {}
  function overlay:Set(target, message, shortcut)
    local slot = slots[target]
    if not slot then
      slot = { target = target, shortcut = shortcut }
      slots[target] = slot
    end
    slot.message = message
  end
  overlay.Refresh = Sync
  owner:HookScript("OnUpdate", function()
    if InCombatLockdown() then return end
    local left, bottom, width, height = owner:GetRect()
    if left ~= ownerLeft or bottom ~= ownerBottom or width ~= ownerWidth or height ~= ownerHeight
      or owner:GetEffectiveScale() ~= ownerScale then
      Sync()
    end
  end)
  owner:HookScript("OnHide", Sync)
  owner:HookScript("OnShow", Sync)
  local events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_REGEN_ENABLED")
  events:SetScript("OnEvent", Sync)
  return overlay
end
