local addonName, ns = ...
local P = ns.Platform
local frame, previewTimer, previewEntry, refreshPending, rebuildPending
local entries, activeEntries, icons = {}, {}, {}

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

local function RefreshIcons()
  local count = #activeEntries
  local size, gap = 32, 5
  for i, entry in ipairs(activeEntries) do
    local icon = icons[i]
    if not icon then
      icon = frame:CreateTexture(nil, "OVERLAY")
      icon:SetSize(size, size)
      icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      icons[i] = icon
    end
    icon:SetTexture(entry.texture)
    icon:ClearAllPoints()
    icon:SetPoint("TOP", frame, "CENTER", (i - (count + 1) / 2) * (size + gap), -80)
    icon:Show()
  end
  for i = count + 1, #icons do icons[i]:Hide() end
end

function ns.SpellProcs_Refresh()
  if not frame then return end
  local opacity = P.GetSpellProcOpacity()
  local preview = previewTimer ~= nil
  local config = GetConfig()
  wipe(activeEntries)
  if preview then
    if previewEntry then activeEntries[1] = previewEntry end
  elseif config and opacity > 0 then
    for _, entry in ipairs(entries) do
      if config.selected[entry.id] and P.IsSpellProcActive(entry) then
        activeEntries[#activeEntries + 1] = entry
      end
    end
  end
  RefreshIcons()
  P.SetSpellProcAlert(frame, preview or #activeEntries > 0, opacity, preview)
end

function ns.SpellProcs_Rebuild()
  local config, class = GetConfig()
  entries = config and P.ReadSpellProcEntries(class, config.discovered) or {}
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
