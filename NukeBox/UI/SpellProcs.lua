local addonName, ns = ...
local P = ns.Platform
local frame, previewTimer, previewEntry, refreshPending, rebuildPending
local entries, activeEntries, icons = {}, {}, {}
local activeOrder, activationSequence = {}, 0
local defaultColor = { 1, 115 / 255, 42 / 255 }

local function GetConfig()
  local class = P.UnitClassToken("player")
  if not class then return nil end
  local db = NukeBoxDB.spellProcs
  local config = db.classes[class]
  if not config then
    config = { selected = {}, discovered = {} }
    if class == "WARRIOR" then config.selected[7384] = db.overpower end
    db.classes[class] = config
  end
  return config, class
end

function ns.SpellProcs_GetEntries()
  return { entries }
end

function ns.SpellProcs_IsEnabled(entry)
  local config = GetConfig()
  return config and config.selected[entry.id] == true
end

function ns.SpellProcs_Toggle(entry)
  local config = GetConfig()
  if not config then return end
  config.selected[entry.id] = not ns.SpellProcs_IsEnabled(entry)
  ns.SpellProcs_Refresh()
end

function ns.SpellProcs_GetColor(entry)
  local config = entry and GetConfig()
  return (config and config.colors and config.colors[entry.id]) or defaultColor
end

function ns.SpellProcs_SetColor(entry, color)
  local config = GetConfig()
  if not config then return end
  config.colors = config.colors or {}
  config.colors[entry.id] = color
  ns.SpellProcs_Preview(entry)
end

local function RefreshIcons()
  local count = #activeEntries
  local size, gap = 32, 5
  for i, entry in ipairs(activeEntries) do
    local item = icons[i]
    if not item then
      item = CreateFrame("Frame", nil, frame)
      item:SetSize(size, size)
      local icon = item:CreateTexture(nil, "ARTWORK")
      icon:SetAllPoints()
      icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      item.icon = icon
      item.border = ns.AddBorder(item, 2, 1, 1, 1, 1)
      icons[i] = item
    end
    item.icon:SetTexture(entry.texture)
    ns.SetBorderColor(item.border, unpack(ns.SpellProcs_GetColor(entry)))
    item:ClearAllPoints()
    item:SetPoint("TOP", frame, "CENTER", (i - (count + 1) / 2) * (size + gap), -80)
    item:Show()
  end
  for i = count + 1, #icons do icons[i]:Hide() end
end

function ns.SpellProcs_Refresh()
  if not frame then return end
  local opacity = P.GetSpellProcOpacity()
  local preview = previewTimer ~= nil
  local config = GetConfig()
  local arcEntry
  wipe(activeEntries)
  if preview then
    arcEntry = previewEntry
    if previewEntry then activeEntries[1] = previewEntry end
  elseif config and opacity > 0 then
    for _, entry in ipairs(entries) do
      if config.selected[entry.id] and P.IsSpellProcActive(entry) then
        activeEntries[#activeEntries + 1] = entry
        if not activeOrder[entry.id] then
          activationSequence = activationSequence + 1
          activeOrder[entry.id] = activationSequence
        end
        if not arcEntry or activeOrder[entry.id] > activeOrder[arcEntry.id] then arcEntry = entry end
      else
        activeOrder[entry.id] = nil
      end
    end
  else
    wipe(activeOrder)
  end
  RefreshIcons()
  P.SetSpellProcAlert(frame, preview or #activeEntries > 0, opacity, preview, ns.SpellProcs_GetColor(arcEntry))
end

function ns.SpellProcs_Rebuild()
  local config, class = GetConfig()
  entries = config and P.ReadSpellProcEntries(class, config.discovered) or {}
  wipe(activeOrder)
  ns.SpellProcs_Refresh()
  ns.Options_Refresh()
end

function ns.SpellProcs_Preview(entry)
  if not frame then return end
  if previewTimer then previewTimer:Cancel() end
  previewEntry = entry or entries[1]
  previewTimer = C_Timer.NewTimer(3, function()
    previewTimer, previewEntry = nil, nil
    ns.SpellProcs_Refresh()
  end)
  ns.SpellProcs_Refresh()
end

local function Discover(event, ...)
  local spellID = P.DiscoverSpellProc(event, ...)
  if not spellID then return end
  for _, entry in ipairs(entries) do
    for _, id in ipairs(entry.signals) do if id == spellID then return end end
  end
  local config = GetConfig()
  if config and not config.discovered[spellID] then
    config.discovered[spellID] = true
    rebuildPending = true
  end
end

function ns.SpellProcs_Init()
  frame = P.CreateSpellProcAlert()
  local events = CreateFrame("Frame")
  for _, event in ipairs(P.SpellProcEvents) do events:RegisterEvent(event) end
  for _, event in ipairs(P.SpellProcUnitEvents) do events:RegisterUnitEvent(event, "player") end
  events:SetScript("OnEvent", function(_, event, ...)
    Discover(event, ...)
    if P.SpellProcRebuildEvents[event] then rebuildPending = true end
    if refreshPending then return end
    refreshPending = true
    -- Read the final spell state after the native event handlers have run.
    C_Timer.After(0, function()
      refreshPending = false
      if rebuildPending then
        rebuildPending = false
        ns.SpellProcs_Rebuild()
      else
        ns.SpellProcs_Refresh()
      end
    end)
  end)
  ns.SpellProcs_Rebuild()
end
