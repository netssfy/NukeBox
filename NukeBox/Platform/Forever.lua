local addonName, ns = ...

local IS_FOREVER = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
if not IS_FOREVER then return end

local P = ns.Platform

local issecretvalue = issecretvalue
local pcall, type, format = pcall, type, string.format
local UnitExists, UnitIsPlayer, UnitName = UnitExists, UnitIsPlayer, UnitName
local UnitClassBase, UnitCanAttack, UnitGUID = UnitClassBase, UnitCanAttack, UnitGUID
local UnitHealth, UnitHealthMax, UnitHealthPercent = UnitHealth, UnitHealthMax, UnitHealthPercent
local UnitIsUnit = UnitIsUnit
local UnitIsConnected, UnitIsDeadOrGhost = UnitIsConnected, UnitIsDeadOrGhost
local UnitIsGhost, GetAreaSpiritHealerTime = UnitIsGhost, GetAreaSpiritHealerTime
local GetRaidTargetIndex, SetRaidTargetIconTexture = GetRaidTargetIndex, SetRaidTargetIconTexture
local IsInInstance, GetInstanceInfo = IsInInstance, GetInstanceInfo
local IsInRaid, GetNumGroupMembers = IsInRaid, GetNumGroupMembers
local GetNumBattlefieldScores, SetBattlefieldScoreFaction = GetNumBattlefieldScores, SetBattlefieldScoreFaction
local RequestBattlefieldScoreData = RequestBattlefieldScoreData
local C_PvP, C_NamePlate, C_ClassColor = C_PvP, C_NamePlate, C_ClassColor
local C_Spell = C_Spell
local C_Map, C_DeathInfo = C_Map, C_DeathInfo
local C_AreaPoiInfo = C_AreaPoiInfo

P.client = "forever"
P.Supports.CarrierUnits = true
P.Supports.HealthPercentText = UnitHealthPercent ~= nil and CurveConstants ~= nil and CurveConstants.ScaleTo100 ~= nil
P.Supports.FriendlyNameplates = true -- flipped to false at runtime by Markers
P.Supports.HealingSpellRange = C_Spell ~= nil and type(C_Spell.IsSpellInRange) == "function"
P.Supports.HealingGroupRange = P.Supports.HealingSpellRange and type(UnitIsUnit) == "function"
P.Supports.BattlefieldMap = type(BattlefieldMap_ToggleUI) == "function"
P.Supports.ScoreTotals = C_PvP ~= nil and C_PvP.GetScoreInfo ~= nil
P.Supports.ScoreRank = P.Supports.ScoreTotals
P.Supports.GraveyardTimer = type(GetAreaSpiritHealerTime) == "function"
  and type(UnitIsGhost) == "function" and C_PvP ~= nil and type(C_PvP.IsMatchComplete) == "function"
P.GraveyardRangeEvents = {
  enter = "AREA_SPIRIT_HEALER_IN_RANGE",
  leave = "AREA_SPIRIT_HEALER_OUT_OF_RANGE",
}
P.Supports.ObjectiveTimers = C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap
  and C_AreaPoiInfo.GetAreaPOIInfo and C_AreaPoiInfo.GetAreaPOISecondsLeft and true or false
P.ObjectiveUpdateEvent = "AREA_POIS_UPDATED"
if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_Map
  and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos then
  P.WarsongBuffEvent = "UNIT_AURA"
end
P.NameplateCVars = { enemies = "nameplateShowEnemies", allies = "nameplateShowFriendlyPlayers" }
-- arena1 = Horde-team carrier, arena2 = Alliance-team carrier (BGEFixed ObjectiveAndRespawn.lua 212-213).
P.CarrierUnits = { "arena1", "arena2" }

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local SPELL_ALERT_OPACITY = "spellActivationOverlayOpacity"
local SPELL_ALERT_ENABLED = "displaySpellActivationOverlays"
P.Supports.SpellProcs = C_CVar and C_CVar.GetCVar and C_CVar.GetCVarBool
  and Settings and Settings.GetSetting and Settings.SetValue
  and C_CVar.GetCVar(SPELL_ALERT_OPACITY) ~= nil and C_CVar.GetCVar(SPELL_ALERT_ENABLED) ~= nil

function P.GetSpellProcOpacity()
  if not C_CVar.GetCVarBool(SPELL_ALERT_ENABLED) then return 0 end
  local opacity = tonumber(C_CVar.GetCVar(SPELL_ALERT_OPACITY)) or 0
  return math.floor(opacity * 100 + 0.5)
end

function P.GetDefaultSpellProcOpacity()
  local default = C_CVar.GetCVarDefault and tonumber(C_CVar.GetCVarDefault(SPELL_ALERT_OPACITY))
  return math.floor((default or 1) * 100 + 0.5)
end

function P.SetSpellProcOpacity(value)
  if not Settings.GetSetting(SPELL_ALERT_OPACITY) then return false end
  Settings.SetValue(SPELL_ALERT_OPACITY, value / 100, true)
  return true
end

local C_SpellBook, C_SpellActivationOverlay = C_SpellBook, C_SpellActivationOverlay
local C_UnitAuras = C_UnitAuras

-- Match localized names to include learned ranks from the player's spellbook.
local HEALING_SPELLS = {
  PRIEST = { 2050, 2054, 2060, 2061, 139, 19236, 47540 },
  PALADIN = { 635, 19750, 20473, 633, 85673 },
  SHAMAN = { 331, 8004, 77472, 61295 },
  DRUID = { 5185, 8936, 774, 18562, 33763, 50464 },
}

if P.Supports.HealingSpellRange and C_Spell.GetSpellName and C_Spell.GetSpellInfo and C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines
  and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemType
  and C_SpellBook.GetSpellBookItemName and C_SpellBook.IsSpellKnown then
  local cachedSpell
  local events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("SPELLS_CHANGED")
  events:SetScript("OnEvent", function() cachedSpell = nil end)

  function P.GetHealingRangeSpell()
    if cachedSpell ~= nil then return cachedSpell or nil end
    cachedSpell = false
    local names, seen = {}, {}
    local bestRange = 0
    local class = plain(UnitClassBase("player"))
    for _, id in ipairs(HEALING_SPELLS[class] or {}) do
      local name = plain(C_Spell.GetSpellName(id))
      if name then names[name] = true end
    end
    if not next(names) then return nil end
    local bank = Enum.SpellBookSpellBank.Player
    for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
      local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
      if line and not line.offSpecID then
        local offset = line.itemIndexOffset
        for slot = offset + 1, offset + line.numSpellBookItems do
          local kind, actionID, spellID = C_SpellBook.GetSpellBookItemType(slot, bank)
          local id = plain(spellID) or plain(actionID)
          if kind == Enum.SpellBookItemType.Spell and id and not seen[id]
            and plain(C_SpellBook.IsSpellKnown(id)) == true then
            local name = plain(C_SpellBook.GetSpellBookItemName(slot, bank))
            if name and names[name] then
              seen[id] = true
              local info = plain(C_Spell.GetSpellInfo(id))
              local range = info and plain(info.maxRange)
              if type(range) == "number" and range > bestRange then
                bestRange, cachedSpell = range, id
              end
            end
          end
        end
      end
    end
    return cachedSpell or nil
  end
end

local PROC_OVERLAY_ID = 7384 -- private container key, independent of the selected spell
local PROC_TEXTURE = 450917 -- GenericArc 01, embedded in the client
local NATIVE_OVERLAY_SIZE = 256 * 0.8

-- Only explicitly reactive abilities use IsSpellUsable. Other entries require an
-- activation glow or the corresponding player proc aura.
local spellProcCatalog = {
  WARRIOR = {
    { id = 7384, ranks = { 11585, 11584, 7887, 7384 }, auras = { 1289681 } }, -- Overpower
    { id = 6572, ranks = { 25288, 11601, 11600, 7379, 6574, 6572 } }, -- Revenge
    { id = 5308, ranks = { 20662, 20661, 20660, 20658, 5308 } }, -- Execute
    { id = 402927, ranks = { 402927 }, auras = { 32216 } }, -- Victory Rush
  },
  PALADIN = {
    { id = 24275, ranks = { 24239, 24274, 24275 } }, -- Hammer of Wrath
    { id = 879, ranks = { 10314, 10313, 10312, 5615, 5614, 879 }, demonOrUndead = true }, -- Exorcism
    { id = 53672, auras = { 53672, 437063, 54149 } }, -- Infusion of Light
    { id = 1311703, auras = { 1311703 } }, -- Echo of Command
    { id = 1311701, auras = { 1311701 } }, -- Echo of Fury
    { id = 1311704, auras = { 1311704 } }, -- Echo of Righteousness
    { id = 1311705, auras = { 1311705 } }, -- Echo of Justice
    { id = 1328198, auras = { 1328198 } }, -- Echo of Light
    { id = 1328206, auras = { 1328206 } }, -- Echo of Wisdom
  },
  HUNTER = {
    { id = 19306, ranks = { 20910, 20909, 19306 } }, -- Counterattack
    { id = 1495, ranks = { 14271, 14270, 14269, 1495 } }, -- Mongoose Bite
    { id = 415407, auras = { 415407 } }, -- Rapid Killing
  },
  ROGUE = {
    { id = 14251, ranks = { 14251 } }, -- Riposte
    { id = 1329283, ranks = { 1329283 } }, -- Shank
    { id = 14143, auras = { 14143 } }, -- Remorseless Attacks
    { id = 14278, auras = { 1329326 } }, -- Ghostly Strike
  },
  PRIEST = {
    { id = 27828, auras = { 27828 } }, -- Focused Casting (Martyrdom)
    { id = 1284536, auras = { 1284536 } }, -- Holy Purpose (Searing Light)
  },
  SHAMAN = {
    { id = 16246, auras = { 16246 } }, -- Clearcasting
    { id = 403, aliases = { 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208 },
      auras = { 408505 }, minStacks = 5 }, -- Maelstrom Weapon / Lightning Bolt
  },
  MAGE = {
    { id = 30455, auras = { 400670 } }, -- Fingers of Frost / Ice Lance
    { id = 5143, aliases = { 5144, 5145, 8416, 8417, 10211, 10212, 25345 }, auras = { 400589 } }, -- Missile Barrage / Arcane Missiles
    { id = 11366, aliases = { 12505, 12522, 12523, 12524, 12525, 12526, 18809 },
      auras = { 400625 }, minStacks = 3 }, -- Hot Streak / Pyroblast
    { id = 12536, auras = { 12536 } }, -- Clearcasting
    { id = 1300140, auras = { 1300140 } }, -- Wit's End
  },
  WARLOCK = {
    { id = 686, aliases = { 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 },
      auras = { 17941 } }, -- Shadow Trance / Shadow Bolt
    { id = 6353, aliases = { 17924 }, auras = { 440873 } }, -- Decimation / Soul Fire
  },
  DRUID = {
    { id = 16870, auras = { 16870 } }, -- Omen of Clarity
    { id = 16886, auras = { 16886 } }, -- Nature's Grace
    { id = 408255, auras = { 408255 } }, -- Eclipse
  },
}

P.Supports.SpellProcAlerts = P.Supports.SpellProcs and C_Spell and C_Spell.IsSpellUsable
  and C_Spell.GetSpellInfo and C_SpellBook and C_SpellBook.IsSpellKnown and SpellActivationOverlayMixin
  and SpellActivationOverlayMixin.ShowAllOverlays and SpellActivationOverlayMixin.HideOverlays
  and Enum and Enum.ScreenLocationType and Enum.ScreenLocationType.LeftRight ~= nil
  and type(CreateFramePool) == "function" and type(Mixin) == "function"

P.SpellProcEvents = {
  "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE",
  "SPELL_UPDATE_COOLDOWN", "UPDATE_SHAPESHIFT_FORM", "PLAYER_TARGET_CHANGED",
  "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
  "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CVAR_UPDATE",
  "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
  "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
}
P.SpellProcUnitEvents = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and { "UNIT_AURA" } or {}
P.SpellProcRebuildEvents = { PLAYER_ENTERING_WORLD = true, SPELLS_CHANGED = true }

local function IsProcSpellKnown(spellID)
  return plain(C_SpellBook.IsSpellKnown(spellID)) == true
    or (C_SpellBook.IsSpellInSpellBook and plain(C_SpellBook.IsSpellInSpellBook(spellID)) == true)
end

local function AddProcSignal(signals, spellID)
  for _, id in ipairs(signals) do if id == spellID then return end end
  signals[#signals + 1] = spellID
end

local function BuildProcEntry(definition)
  local signals = { definition.id }
  for _, id in ipairs(definition.ranks or {}) do AddProcSignal(signals, id) end
  for _, id in ipairs(definition.aliases or {}) do AddProcSignal(signals, id) end
  for _, id in ipairs(definition.auras or {}) do AddProcSignal(signals, id) end
  local name, texture
  for _, id in ipairs(signals) do
    local info = plain(C_Spell.GetSpellInfo(id))
    name, texture = info and plain(info.name), info and plain(info.iconID)
    if type(name) == "string" and type(texture) == "number" then break end
  end
  if type(name) ~= "string" or type(texture) ~= "number" then return nil end
  return {
    id = definition.id, name = name, texture = texture, signals = signals,
    ranks = definition.ranks, auras = definition.auras, minStacks = definition.minStacks,
    demonOrUndead = definition.demonOrUndead,
  }
end

function P.ReadSpellProcEntries(classToken, discovered)
  local entries, covered = {}, {}
  for _, definition in ipairs(spellProcCatalog[classToken] or {}) do
    local entry = BuildProcEntry(definition)
    if entry then
      entries[#entries + 1] = entry
      for _, id in ipairs(entry.signals) do covered[id] = true end
    end
  end
  local additional = {}
  for id in pairs(discovered or {}) do
    if type(id) == "number" and not covered[id] then
      local entry = BuildProcEntry({ id = id })
      if entry then additional[#additional + 1] = entry end
    end
  end
  table.sort(additional, function(a, b) return a.id < b.id end)
  for _, entry in ipairs(additional) do entries[#entries + 1] = entry end
  return entries
end

function P.DiscoverSpellProc(event, spellID)
  if event ~= "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" and event ~= "SPELL_ACTIVATION_OVERLAY_SHOW" then return nil end
  spellID = plain(spellID)
  if type(spellID) == "number" and IsProcSpellKnown(spellID) then return spellID end
end

local function HasProcAura(entry)
  if not entry.auras or not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then return false end
  for _, auraID in ipairs(entry.auras) do
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, auraID)
    aura = ok and plain(aura) or nil
    if aura and plain(aura.spellId) == auraID then
      if not entry.minStacks then return true end
      local stacks = plain(aura.applications)
      if type(stacks) == "number" and stacks >= entry.minStacks then return true end
    end
  end
  return false
end

function P.IsSpellProcActive(entry)
  if plain(UnitIsDeadOrGhost("player")) == true then return false end
  local native = SpellActivationOverlayFrame and plain(SpellActivationOverlayFrame.overlaysInUse)
  for _, spellID in ipairs(entry.signals) do
    local overlays = native and plain(native[spellID])
    if overlays and next(overlays) then return false end
  end
  if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
    for _, spellID in ipairs(entry.signals) do
      if plain(C_SpellActivationOverlay.IsSpellOverlayed(spellID)) == true then return true end
    end
  end
  if HasProcAura(entry) then return true end
  if entry.ranks and plain(UnitExists("target")) == true then
    if entry.demonOrUndead then
      local _, creatureID = UnitCreatureType("target")
      creatureID = plain(creatureID)
      if (creatureID ~= 3 and creatureID ~= 6) or plain(UnitCanAttack("player", "target")) ~= true
        or plain(UnitIsDeadOrGhost("target")) == true then return false end
    end
    for _, spellID in ipairs(entry.ranks) do
      if IsProcSpellKnown(spellID) then
        local usable, insufficientPower = C_Spell.IsSpellUsable(spellID)
        return plain(usable) == true or plain(insufficientPower) == true
      end
    end
  end
  return false
end

function P.CreateSpellProcAlert()
  local frame = CreateFrame("Frame", nil, UIParent)
  Mixin(frame, SpellActivationOverlayMixin)
  frame.overlaysInUse = {}
  frame.overlayPool = CreateFramePool("FRAME", frame, "SpellActivationOverlayTemplate")
  frame:SetSize(NATIVE_OVERLAY_SIZE, NATIVE_OVERLAY_SIZE)
  frame:SetPoint("CENTER", UIParent, "CENTER")
  frame:EnableMouse(false)
  return frame
end

function P.SetSpellProcAlert(frame, shown, opacity, preview, color)
  frame:SetAlpha(opacity / 100)
  frame:SetFrameStrata(preview and "TOOLTIP" or "HIGH")
  if frame.procShown == shown and (not shown or frame.procColor == color) then return end
  frame.procShown, frame.procColor = shown, color
  if shown then
    frame:ShowAllOverlays(PROC_OVERLAY_ID, PROC_TEXTURE, Enum.ScreenLocationType.LeftRight, 1,
      color[1] * 255, color[2] * 255, color[3] * 255)
  else
    frame:HideOverlays(PROC_OVERLAY_ID)
  end
end

P.Supports.QueueInviteTimer = type(GetMaxBattlefieldID) == "function"
  and type(GetBattlefieldStatus) == "function" and type(GetBattlefieldPortExpiration) == "function"
P.QueueInviteEvent = "UPDATE_BATTLEFIELD_STATUS"
P.Supports.QueueInviteActions = type(PVPReadyDialog_Showing) == "function"

function P.ReadQueueInvites()
  local invites, hasPending = {}, false
  local count = plain(GetMaxBattlefieldID())
  if type(count) ~= "number" then return invites, hasPending end
  for slot = 1, count do
    local status, name = GetBattlefieldStatus(slot)
    if plain(status) == "confirm" then
      hasPending = true
      local seconds = plain(GetBattlefieldPortExpiration(slot))
      if type(seconds) == "number" and seconds > 0 then
        invites[#invites + 1] = { slot = slot, name = plain(name), seconds = seconds }
      end
    end
  end
  return invites, hasPending
end

function P.OpenQueueInviteConfirmation(slot, name)
  local status, currentName = GetBattlefieldStatus(slot)
  if plain(status) ~= "confirm" or plain(currentName) ~= name then return end
  local seconds = plain(GetBattlefieldPortExpiration(slot))
  if type(seconds) ~= "number" or seconds <= 0 then return end
  local dialog = PVPReadyDialog
  if dialog and plain(dialog.activeIndex) == slot then
    dialog:Show()
    dialog:Raise()
  else
    print("NukeBox：请从小地图的战场队列图标处理此邀请。")
  end
end

function P.IsBattlefieldMapShown()
  return BattlefieldMapFrame ~= nil and BattlefieldMapFrame:IsShown()
end

function P.ToggleBattlefieldMap()
  BattlefieldMap_ToggleUI()
end

function P.ObserveBattlefieldMap(onChange)
  local function HookMap()
    BattlefieldMapFrame:HookScript("OnShow", onChange)
    BattlefieldMapFrame:HookScript("OnHide", onChange)
  end
  if BattlefieldMapFrame then
    HookMap()
    return
  end
  local listener = CreateFrame("Frame")
  listener:RegisterEvent("ADDON_LOADED")
  listener:SetScript("OnEvent", function(self, _, name)
    if name == "Blizzard_BattlefieldMap" and BattlefieldMapFrame then
      self:UnregisterEvent("ADDON_LOADED")
      HookMap()
      onChange()
    end
  end)
end

local cooldownCategory = Enum and Enum.CooldownViewerCategory
local cooldownGroups = {}
if cooldownCategory and cooldownCategory.Essential ~= nil and cooldownCategory.Utility ~= nil then
  cooldownGroups[cooldownCategory.Essential] = 1
  cooldownGroups[cooldownCategory.Utility] = 2
  for _, name in ipairs({ "EquipSlotEssential", "SpecAgnosticEssential" }) do
    local category = cooldownCategory[name]
    if category then cooldownGroups[category] = 3 end
  end
end

P.Supports.KeyCooldowns = cooldownCategory and cooldownCategory.Essential ~= nil
  and cooldownCategory.Utility ~= nil and C_CooldownViewer and C_Spell
  and CooldownViewerSettings and CooldownViewerSettings.GetDataProvider
  and C_Spell.GetSpellInfo and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldownDuration
  and C_Spell.GetSpellCharges and C_Spell.GetSpellChargeDuration and EventRegistry
  and GetInventoryItemID and GetInventoryItemTexture and GetInventoryItemCooldown
  and C_Item and C_Item.GetItemNameByID and true or false
local cooldownProviderMixin = CooldownViewerSettingsDataProviderMixin
local cooldownItemMixin = CooldownViewerSettingsItemMixin
P.Supports.KeyCooldownEditing = P.Supports.KeyCooldowns and cooldownCategory.HiddenActive ~= nil
  and Enum.CooldownLayoutStatus and Enum.CooldownLayoutStatus.Success ~= nil
  and cooldownProviderMixin and cooldownProviderMixin.SetCooldownToCategory and cooldownProviderMixin.GetCooldownDefaults
  and cooldownItemMixin and cooldownItemMixin.CanCategoryBeTargetForSourceCategory
  and CooldownViewerSettings.GetLayoutManager and CooldownViewerSettings.SaveCurrentLayout and true or false
P.Supports.CooldownVoice = C_VoiceChat and C_VoiceChat.GetTtsVoices
  and C_VoiceChat.SpeakText and true or false
local GetDialogCVar = C_CVar and C_CVar.GetCVarBool or GetCVarBool
local SetDialogCVar = C_CVar and C_CVar.SetCVar or SetCVar
P.Supports.CooldownDialogSound = type(GetDialogCVar) == "function" and type(SetDialogCVar) == "function"
function P.IsCooldownDialogSoundEnabled()
  return GetDialogCVar("Sound_EnableDialog")
end
function P.SetCooldownDialogSound(enabled)
  SetDialogCVar("Sound_EnableDialog", enabled and "1" or "0")
end
P.KeyCooldownEvents = {
  rebuild = { "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED", "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" },
  update = { "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_USABLE",
    "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" },
}
P.KeyCooldownFailureEvents = { "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }

function P.FailedKeyCooldownSpell(unit, _, spellID)
  if plain(unit) ~= "player" then return nil end
  spellID = plain(spellID)
  if type(spellID) == "number" then return spellID end
end

function P.ObserveKeyCooldownAttempts(callback)
  if type(hooksecurefunc) ~= "function" then return end
  local function Notify(spellID)
    spellID = plain(spellID)
    if type(spellID) == "number" and spellID > 0 then callback(spellID) end
  end
  if type(UseAction) == "function" and type(GetActionInfo) == "function" then
    hooksecurefunc("UseAction", function(slot)
      slot = plain(slot)
      if type(slot) ~= "number" then return end
      local actionType, spellID = GetActionInfo(slot)
      if plain(actionType) == "spell" then Notify(spellID) end
    end)
  end
  if type(CastSpellByID) == "function" then
    hooksecurefunc("CastSpellByID", Notify)
  end
  if type(CastSpellByName) == "function" then
    hooksecurefunc("CastSpellByName", function(name)
      name = plain(name)
      if type(name) ~= "string" then return end
      local info = plain(C_Spell.GetSpellInfo(name))
      if info then Notify(info.spellID) end
    end)
  end
end

local characterKey
function P.CharacterKey()
  characterKey = characterKey or plain(UnitGUID("player"))
  return characterKey
end

function P.ObserveKeyCooldownLayout(owner, callback)
  EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", callback, owner)
end

local function GetCooldownProvider()
  local settings = CooldownViewerSettings
  local provider = settings and settings.GetDataProvider and settings:GetDataProvider()
  if provider and provider.GetOrderedCooldownIDs and provider.GetCooldownInfoForID then return provider end
end

local function ReadCooldownEntry(id, info)
  local slot = plain(info.equipSlot)
  local baseSpellID = plain(info.spellID)
  local chargeSpellID = plain(info.overrideSpellID) or baseSpellID
  local spellID = plain(info.overrideTooltipSpellID) or chargeSpellID
  local itemID, name, texture
  if slot then
    itemID = plain(GetInventoryItemID("player", slot))
    texture = plain(GetInventoryItemTexture("player", slot))
    name = itemID and plain(C_Item.GetItemNameByID(itemID))
  elseif spellID then
    local spell = plain(C_Spell.GetSpellInfo(spellID))
    if not spell and chargeSpellID then spell = plain(C_Spell.GetSpellInfo(chargeSpellID)) end
    if not spell and baseSpellID then spell = plain(C_Spell.GetSpellInfo(baseSpellID)) end
    name = spell and plain(spell.name)
    texture = spell and plain(spell.iconID)
  end
  if texture then
    return {
      id = id, spellID = spellID, chargeSpellID = chargeSpellID, baseSpellID = baseSpellID,
      charges = plain(info.charges), slot = slot, itemID = itemID, name = name, texture = texture,
    }
  end
end

local function TargetCooldownCategory(provider, id, group)
  local defaults = plain(provider:GetCooldownDefaults(id))
  local source = defaults and plain(defaults.category)
  local target = ({ cooldownCategory.Essential, cooldownCategory.Utility, source, cooldownCategory.HiddenActive })[group]
  if group == 3 and cooldownGroups[source] ~= 3 then return nil end
  if target and cooldownItemMixin:CanCategoryBeTargetForSourceCategory(target, source) then return target end
end

local function ReadCooldownLayout(includeHidden)
  local provider = GetCooldownProvider()
  if not provider then return nil end
  local layout = { {}, {}, {} }
  if includeHidden then layout[4] = {} end
  for _, id in ipairs(provider:GetOrderedCooldownIDs() or {}) do
    local info = plain(provider:GetCooldownInfoForID(id))
    local category = info and plain(info.category)
    local group = cooldownGroups[category]
    if includeHidden and category == cooldownCategory.HiddenActive then group = 4 end
    if group and plain(info.isKnown) and not (CDM_HIDE_INVISIBLE_ITEMS and plain(info.isInvisible)) then
      local entry = ReadCooldownEntry(id, info)
      if entry then
        if includeHidden then
          entry.group, entry.targets = group, {}
          for destination = 1, 4 do
            entry.targets[destination] = TargetCooldownCategory(provider, id, destination) ~= nil
          end
        end
        local entries = layout[group]
        entries[#entries + 1] = entry
      end
    end
  end
  return layout
end

function P.ReadKeyCooldownLayout()
  return ReadCooldownLayout(false)
end

function P.ReadKeyCooldownCandidates()
  return ReadCooldownLayout(true)
end

function P.CanEditKeyCooldownLayout()
  return P.Supports.KeyCooldownEditing and not InCombatLockdown() and GetCooldownProvider() ~= nil
    and CooldownViewerSettings:GetLayoutManager() ~= nil
end

function P.SetKeyCooldownGroup(id, group)
  if not P.CanEditKeyCooldownLayout() then return false, "请在脱战后编辑冷却组" end
  local provider = GetCooldownProvider()
  local info = plain(provider:GetCooldownInfoForID(id))
  local current = info and plain(info.category)
  if not info or not plain(info.isKnown) or (not cooldownGroups[current] and current ~= cooldownCategory.HiddenActive) then
    return false, "该冷却项目已不可用，请重新选择"
  end
  local target = TargetCooldownCategory(provider, id, group)
  if not target then return false, "该项目不能移至此分组" end
  if current == target then return true end
  local status = plain(provider:SetCooldownToCategory(id, target))
  if status ~= Enum.CooldownLayoutStatus.Success then
    return false, "原生冷却布局拒绝了此次修改"
  end
  local manager = CooldownViewerSettings:GetLayoutManager()
  if not manager:HasPendingChanges() then manager:SetHasPendingChanges(true, true) end
  CooldownViewerSettings:SaveCurrentLayout()
  return true
end

local function IsSecret(value)
  return issecretvalue and issecretvalue(value)
end

local function ClearKeyCooldown(widget)
  if widget then widget:Clear() end
  return false, 0
end

local function UnknownKeyCooldown(widget)
  if widget then widget:Clear() end
  return nil, nil
end

local function DurationValue(duration, method)
  if IsSecret(duration) or not duration or not duration[method] then return nil end
  local ok, value = pcall(duration[method], duration)
  if ok then return plain(value) end
end

local function RemainingTime(start, duration)
  if type(start) ~= "number" or type(duration) ~= "number" then return nil end
  if start <= 0 or duration <= 0 then return 0 end
  return math.max(0, start + duration - GetTime())
end

local function IsSpellOnGCD(info)
  local rawOnGCD = info.isOnGCD
  if IsSecret(rawOnGCD) then return nil end
  if rawOnGCD ~= nil then return rawOnGCD end
  local gcd = plain(C_Spell.GetSpellCooldown(61304))
  if not gcd or plain(gcd.isActive) == false then return false end
  local start, duration = plain(info.startTime), plain(info.duration)
  local gcdStart, gcdDuration = plain(gcd.startTime), plain(gcd.duration)
  if start and duration and gcdStart and gcdDuration then
    return math.abs(start - gcdStart) < 0.01 and math.abs(duration - gcdDuration) < 0.01
  end
  -- The generated isOnGCD flag is optional. If the global cooldown itself
  -- is active but its timing is unreadable, rely on the ignore-GCD duration.
  if plain(gcd.isActive) ~= true then return false end
end

local function HasDuration(duration)
  if IsSecret(duration) then return true end
  return duration ~= nil
end

local function ReadDuration(duration)
  if not HasDuration(duration) then return nil, nil end
  local seconds = DurationValue(duration, "GetRemainingDuration")
  local active = DurationValue(duration, "IsActive")
  if active == false then return false, 0 end
  if type(seconds) == "number" then
    return seconds > 0, math.max(0, seconds)
  end
  if active == true then return true, nil end
  if DurationValue(duration, "IsZero") == true then return false, 0 end
  return nil, nil
end

local function ShowRawCooldown(widget, start, duration, rate, seconds)
  if widget then widget:SetCooldown(start, duration, rate or 1) end
  return true, seconds
end

local function ReadSpellCooldown(widget, spellID)
  local rawInfo = C_Spell.GetSpellCooldown(spellID)
  local info = plain(rawInfo)
  local duration = C_Spell.GetSpellCooldownDuration(spellID, true)
  if not IsSecret(rawInfo) and not rawInfo and not HasDuration(duration) then return false, 0 end
  local active, seconds = ReadDuration(duration)
  local onGCD, rawSeconds, start, span, rate, reportedActive
  if info then
    onGCD = IsSpellOnGCD(info)
    start, span, rate = plain(info.startTime), plain(info.duration), plain(info.modRate)
    reportedActive = plain(info.isActive)
    if onGCD == false then rawSeconds = RemainingTime(start, span) end
  end

  -- The ignore-GCD duration is more specific than the regular cooldown flags.
  if active == true then
    if widget then widget:SetCooldownFromDurationObject(duration, true) end
    return true, seconds or rawSeconds
  end
  if rawSeconds and rawSeconds > 0 and plain(info.isEnabled) ~= false then
    return ShowRawCooldown(widget, start, span, rate, rawSeconds)
  end
  if active == false or rawSeconds == 0 or onGCD == true
    or reportedActive == false or (info and plain(info.isEnabled) == false) then
    return false, 0
  end
  if HasDuration(duration) and reportedActive == true and onGCD == false then
    if widget then widget:SetCooldownFromDurationObject(duration, true) end
    return true, rawSeconds
  end
  return nil, nil
end

local function ReadChargeCooldown(widget, spellID, charges)
  local available = charges and plain(charges.currentCharges)
  if available and available > 0 then return false, 0 end
  local start = charges and plain(charges.cooldownStartTime)
  local span = charges and plain(charges.cooldownDuration)
  local rate = charges and plain(charges.chargeModRate)
  local rawSeconds = RemainingTime(start, span)
  local duration = C_Spell.GetSpellChargeDuration(spellID)
  local active, seconds = ReadDuration(duration)
  if active == true then
    if widget then widget:SetCooldownFromDurationObject(duration, true) end
    return true, seconds or rawSeconds
  end
  if rawSeconds and rawSeconds > 0 then
    return ShowRawCooldown(widget, start, span, rate, rawSeconds)
  end
  if active == false or rawSeconds == 0 or (charges and plain(charges.isActive) == false) then return false, 0 end
  if (available == 0 or (charges and plain(charges.isActive) == true)) and HasDuration(duration) then
    if widget then widget:SetCooldownFromDurationObject(duration, true) end
    return true, nil
  end
  return nil, nil
end

local function ReadKeyCooldown(widget, entry, requireExhaustedCharges)
  if entry.slot then
    local start, duration, enabled, onGCD = GetInventoryItemCooldown("player", entry.slot)
    if plain(onGCD) or plain(enabled) == 0 then return ClearKeyCooldown(widget) end
    local remaining = RemainingTime(plain(start), plain(duration))
    if remaining and remaining > 0 then
      if widget then widget:SetCooldown(start, duration) end
      return true, remaining
    end
    if remaining == nil then return UnknownKeyCooldown(widget) end
    return ClearKeyCooldown(widget)
  end

  local chargeSpellID = entry.chargeSpellID or entry.spellID
  local rawCharges = C_Spell.GetSpellCharges(chargeSpellID)
  if not IsSecret(rawCharges) and not rawCharges and entry.charges
    and entry.baseSpellID and entry.baseSpellID ~= chargeSpellID then
    chargeSpellID = entry.baseSpellID
    rawCharges = C_Spell.GetSpellCharges(chargeSpellID)
  end
  local charges = plain(rawCharges)
  if requireExhaustedCharges and (charges or entry.charges or IsSecret(rawCharges)) then
    local available = charges and plain(charges.currentCharges)
    if available ~= 0 then return nil, nil end
  end
  if charges or (entry.charges and IsSecret(rawCharges)) then
    local active, seconds = ReadChargeCooldown(widget, chargeSpellID, charges)
    if active then return active, seconds end
    if active == false then return ClearKeyCooldown(widget) end
    return UnknownKeyCooldown(widget)
  end

  -- A tooltip override, the cast spell and the base spell can point at different
  -- cooldowns for a single configured entry.
  local candidates = { entry.spellID, chargeSpellID, entry.baseSpellID }
  local visited, uncertain = {}, false
  for _, spellID in ipairs(candidates) do
    if not visited[spellID] then
      visited[spellID] = true
      local active, seconds = ReadSpellCooldown(widget, spellID)
      if active then return active, seconds end
      if active == nil then uncertain = true end
    end
  end
  if uncertain then return UnknownKeyCooldown(widget) end
  return ClearKeyCooldown(widget)
end

function P.SetKeyCooldown(widget, entry)
  return ReadKeyCooldown(widget, entry)
end

function P.ReadBlockedKeyCooldown(entry)
  return ReadKeyCooldown(nil, entry, true)
end

local function IsChineseVoice(voice)
  local name = voice.name and voice.name:lower() or ""
  for _, token in ipairs({ "chinese", "mandarin", "zh-cn", "huihui", "kangkang", "yaoyao",
    "中文", "普通话", "中国", "慧慧", "康康", "瑶瑶" }) do
    if name:find(token, 1, true) then return true end
  end
  return false
end

P.CooldownVoiceEvents = {
  started = "VOICE_CHAT_TTS_PLAYBACK_STARTED",
  failed = "VOICE_CHAT_TTS_PLAYBACK_FAILED",
}

function P.CooldownVoiceError(status)
  status = plain(status)
  for name, value in pairs(Enum.VoiceTtsStatusCode or {}) do
    if status == value then return name end
  end
  return tostring(status or "未知")
end

function P.GetCooldownVoiceRate()
  local settings = C_TTSSettings
  local rate = settings and settings.GetSpeechRate and settings.GetSpeechRate() or 0
  return math.max(-10, math.min(10, rate))
end

function P.SpeakCooldown(text, rate)
  if not P.Supports.CooldownVoice then return false, "客户端不支持文字转语音" end
  if P.Supports.CooldownDialogSound and not P.IsCooldownDialogSoundEnabled() then
    return false, "请开启游戏对话音效（Sound_EnableDialog）"
  end
  local voices = C_VoiceChat.GetTtsVoices()
  if not voices or not voices[1] then return false, "没有可用的系统语音音色" end

  local settings = C_TTSSettings
  local standard = Enum.TtsVoiceType and Enum.TtsVoiceType.Standard
  local preferred = settings and settings.GetVoiceOptionID and standard
    and settings.GetVoiceOptionID(standard)
  local selected, chinese
  for _, voice in ipairs(voices) do
    if voice.voiceID == preferred then selected = voice end
    if not chinese and IsChineseVoice(voice) then chinese = voice end
  end
  selected = selected or voices[1]
  if GetLocale() == "zhCN" and chinese and not IsChineseVoice(selected) then selected = chinese end
  rate = rate or P.GetCooldownVoiceRate()
  local volume = settings and settings.GetSpeechVolume and settings.GetSpeechVolume() or 85
  if volume <= 0 then volume = 85 end
  local ok, err = pcall(C_VoiceChat.SpeakText, selected.voiceID, text, rate, volume, false)
  if not ok then return false, tostring(err) end
  return true, selected.name or tostring(selected.voiceID)
end

-- Forever names are "First<SEP>Surname" without realms (BGEFixed Main.lua 66-68, 158-190).
local UsesSurnames = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
local SEP = UsesSurnames and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or "-"

function P.UnitKey(unit)
  if type(unit) ~= "string" or not UnitExists(unit) or UnitIsPlayer(unit) == false then return nil end
  local n, s = UnitName(unit)
  if issecretvalue and (issecretvalue(n) or issecretvalue(s)) then return nil end
  if type(n) ~= "string" or n == "" or n == UNKNOWNOBJECT then return nil end
  if type(s) == "string" and s ~= "" then return n .. SEP .. s end
  return n
end

function P.IsInBattleground()
  local _, instanceType = IsInInstance()
  return instanceType == "pvp"
end

function P.BattlegroundSize()
  local maxPlayers = plain(select(5, GetInstanceInfo()))
  if type(maxPlayers) ~= "number" or maxPlayers <= 0 or maxPlayers > 40 then return 40 end
  return maxPlayers
end

function P.GroupSize()
  if not IsInRaid() then return 0 end
  return GetNumGroupMembers() or 0
end

-- Scoreboard ----------------------------------------------------------------

local ALL_TEAMS = -1
local scoreFaction = ALL_TEAMS
local reasserting = false
local allyFaction = nil

hooksecurefunc("SetBattlefieldScoreFaction", function(f) scoreFaction = f end)

function P.ResetMatch()
  allyFaction = nil
end

function P.RequestScores()
  RequestBattlefieldScoreData()
end

function P.IsMatchComplete()
  return C_PvP.IsMatchComplete()
end

-- Alterac Valley has separate POI IDs for contested objectives. An ownership
-- icon can still carry stale seconds during a map update, so it wins over time.
local ALTERAC_GROUPS = {
  [1353] = "allianceTower", [1354] = "allianceTower",
  [1356] = "allianceTower", [1357] = "allianceTower",
  [1381] = "allianceTower", [1382] = "allianceTower",
  [1390] = "allianceTower", [1391] = "allianceTower",
  [1378] = "hordeTower", [1379] = "hordeTower",
  [1406] = "hordeTower", [1407] = "hordeTower",
  [1363] = "hordeTower", [1364] = "hordeTower",
  [1529] = "hordeTower", [1530] = "hordeTower",
  [1396] = "allianceGraveyard", [1397] = "allianceGraveyard",
  [1399] = "allianceGraveyard", [1400] = "allianceGraveyard",
  [1393] = "allianceGraveyard", [1394] = "allianceGraveyard",
  [1372] = "hordeGraveyard", [1373] = "hordeGraveyard",
  [1375] = "hordeGraveyard", [1376] = "hordeGraveyard",
  [1369] = "hordeGraveyard", [1370] = "hordeGraveyard",
  [1387] = "neutralGraveyard", [1388] = "neutralGraveyard",
}
local ALTERAC_SETTLED = { [8] = true, [10] = true, [11] = true, [13] = true, [15] = true, [55] = true }
local ARATHI_ATTACKERS = {
  [17] = 1, [19] = 2, [22] = 1, [24] = 2, [27] = 1, [29] = 2,
  [32] = 1, [34] = 2, [37] = 1, [39] = 2,
}
local DARKSPEAR_ATTACKERS = {
  [32] = 1, [34] = 2, [147] = 1, [149] = 2, [152] = 1, [154] = 2, [218] = 1, [219] = 2,
}
local DARKSPEAR_NODES = { [8768] = true, [8771] = true, [8772] = true, [8773] = true }

P.Battlegrounds = {
  { key = "warsong", label = "战歌峡谷", instance = 489, map = 1460, title = "战歌战术提示" },
  {
    key = "arathi", label = "阿拉希盆地", instance = 529,
    title = "阿拉希争夺倒计时", map = 1461, duration = 60, attackers = ARATHI_ATTACKERS,
  },
  {
    key = "darkspear", label = "黑矛群岛", instance = 2997,
    title = "黑矛群岛争夺倒计时", map = 2524, duration = 60, attackers = DARKSPEAR_ATTACKERS,
  },
  { key = "alterac", label = "奥特兰克山谷", instance = 30, title = "奥山争夺倒计时", map = 1459, duration = 300 },
}
local battlegroundByInstance = {}
for _, battleground in ipairs(P.Battlegrounds) do
  battlegroundByInstance[battleground.instance] = battleground
end

function P.GetBattleground()
  if P.IsInBattleground() then
    return battlegroundByInstance[plain(select(8, GetInstanceInfo()))]
  end
end

function P.GetObjectiveBattleground()
  local battleground = P.GetBattleground()
  if battleground and battleground.title and not P.IsMatchComplete() then
    return battleground
  end
end

function P.ObjectiveMatchElapsed()
  local elapsed = GetBattlefieldInstanceRunTime and plain(GetBattlefieldInstanceRunTime())
  if type(elapsed) == "number" and elapsed > 0 then return elapsed / 1000 end
end

local function ObjectiveState(battleground, id, texture, atlas)
  local map = battleground.map
  if map == 1459 then
    if ALTERAC_SETTLED[texture] then return false end
    if ALTERAC_GROUPS[id] then return true, nil, ALTERAC_GROUPS[id] end
  elseif type(texture) == "number" and (DARKSPEAR_NODES[id] and map == 2524
    or map == 1461 and texture >= 16 and texture <= 40) then
    local attacker = battleground.attackers[texture]
    local owner
    if not attacker then
      if type(atlas) == "string" then
        atlas = atlas:lower()
        if atlas:find("alliance", 1, true) then owner = 1 elseif atlas:find("horde", 1, true) then owner = 2 elseif atlas:find("neutral", 1, true) then owner = 0 end
      end
      if map == 1461 and owner == nil then
        local offset = (texture - 16) % 5
        owner = ({ [0] = 0, [2] = 1, [4] = 2 })[offset]
      end
    end
    return attacker ~= nil, attacker, nil, owner
  end
end

local function MapCoordinates(position)
  position = plain(position)
  if not position then return end
  local x, y = position:GetXY()
  x, y = plain(x), plain(y)
  if type(x) == "number" and type(y) == "number"
    and x >= 0 and x <= 1 and y >= 0 and y <= 1 and (x ~= 0 or y ~= 0) then
    return x, y
  end
end

-- Classic placement, pending validation on the Forever map.
local WARSONG_BUFFS = {
  restoration = { spell = 23493, alliance = { 1317.506, 1550.851 }, horde = { 1110.451, 1353.656 } },
  berserking = { spell = 23505, alliance = { 1320.09, 1378.79 }, horde = { 1139.688, 1560.288 } },
}

function P.ReadWarsongBuffPickup(battleground, kind, now)
  if not P.WarsongBuffEvent or battleground.key ~= "warsong" then return end
  local buff = WARSONG_BUFFS[kind]
  if not buff then return end
  local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, buff.spell)
  if not ok then return end
  aura = plain(aura)
  if not aura or plain(aura.spellId) ~= buff.spell then return end
  local duration, expires = plain(aura.duration), plain(aura.expirationTime)
  if type(duration) ~= "number" or duration <= 0 or type(expires) ~= "number" then return end
  local started = expires - duration
  if expires <= now or started < now - 2 or started > now then return end

  local position = plain(C_Map.GetPlayerMapPosition(battleground.map, "player"))
  if not MapCoordinates(position) then return end
  local instance, world = C_Map.GetWorldPosFromMapPos(battleground.map, position)
  world = plain(world)
  if plain(instance) ~= battleground.instance or not world then return end
  local x, y = world:GetXY()
  x, y = plain(x), plain(y)
  if type(x) ~= "number" or type(y) ~= "number" then return end
  for _, side in ipairs({ "alliance", "horde" }) do
    local point = buff[side]
    if (x - point[1]) ^ 2 + (y - point[2]) ^ 2 <= 25 ^ 2 then return side, started end
  end
end

function P.ReadBattlegroundObjectives(battleground)
  local ids = plain(C_AreaPoiInfo.GetAreaPOIForMap(battleground.map))
  if type(ids) ~= "table" or #ids == 0 then return nil end

  local objectives = {}
  for _, rawID in ipairs(ids) do
    local id = plain(rawID)
    local poi = type(id) == "number" and plain(C_AreaPoiInfo.GetAreaPOIInfo(battleground.map, id))
    local name = poi and plain(poi.name)
    if type(name) == "string" and name ~= "" then
      local texture = plain(poi.textureIndex)
      local contested, attacker, group, owner = ObjectiveState(battleground, id, texture, plain(poi.atlasName))
      if contested ~= nil then
        local seconds = contested and plain(C_AreaPoiInfo.GetAreaPOISecondsLeft(id))
        if type(seconds) ~= "number" or seconds <= 0 then seconds = nil end
        local previous = objectives[name]
        if not previous or not contested or (previous.contested and seconds) then
          local x, y = MapCoordinates(poi.position)
          objectives[name] = {
            contested = contested, attacker = attacker, seconds = seconds, group = group, owner = owner, x = x, y = y,
          }
        end
      end
    end
  end
  if next(objectives) then return objectives end
end

function P.ReadResourceScores(battleground)
  local widgets = C_UIWidgetManager
  if not widgets then return end
  local function Valid(a, h, maximum)
    return type(a) == "number" and type(h) == "number" and type(maximum) == "number"
      and maximum > 0 and a >= 0 and h >= 0 and a <= maximum and h <= maximum
  end
  local function ReadBar(id)
    if not widgets.GetDoubleStatusBarWidgetVisualizationInfo then return end
    local info = plain(widgets.GetDoubleStatusBarWidgetVisualizationInfo(id))
    if not info then return end
    local a, h, maximum = plain(info.leftBarValue), plain(info.rightBarValue), plain(info.leftBarMax)
    if maximum == plain(info.rightBarMax) and Valid(a, h, maximum) then
      return a, h, maximum
    end
  end
  if battleground.key == "darkspear" then return ReadBar(7467) end
  if battleground.key ~= "arathi" then return end
  local a, h, maximum = ReadBar(1671)
  if a then return a, h, maximum end
  if widgets.GetIconAndTextWidgetVisualizationInfo then
    local function Read(id)
      local info = plain(widgets.GetIconAndTextWidgetVisualizationInfo(id))
      local text = info and plain(info.text)
      if type(text) ~= "string" then return end
      local value, cap = text:match("(%d+)%s*/%s*(%d+)")
      return tonumber(value), tonumber(cap)
    end
    local otherMax
    a, maximum = Read(1893)
    h, otherMax = Read(1894)
    if maximum ~= otherMax then return end
  end
  if Valid(a, h, maximum) then
    return a, h, maximum
  end
end

function P.ResourcePlayerSide()
  local faction = plain(UnitFactionGroup("player"))
  if faction == "Alliance" then return 1 elseif faction == "Horde" then return 2 end
end

function P.CanShowGraveyardTimer()
  return P.IsInBattleground() and plain(UnitIsGhost("player")) == true and not P.IsMatchComplete()
end

function P.GraveyardSeconds()
  local seconds = plain(GetAreaSpiritHealerTime())
  if type(seconds) == "number" and seconds > 0 then return seconds end
end

local function GraveyardMapID()
  local battleground = P.GetBattleground()
  if battleground and battleground.map then return battleground.map end
  local mapID = C_Map and C_Map.GetBestMapForUnit and plain(C_Map.GetBestMapForUnit("player"))
  if type(mapID) == "number" and mapID > 0 then return mapID end
end

local function GraveyardRecord(mapID, id, name, x, y)
  if type(id) ~= "number" or id <= 0 then
    if not x then return end
    id = format("%d:%.4f:%.4f", mapID, x, y)
  end
  if type(name) ~= "string" or name == "" then
    name = x and format("墓地 (%.1f, %.1f)", x * 100, y * 100) or format("墓地 #%d", id)
  end
  return { id = id, name = name, mapID = mapID, x = x, y = y }
end

-- Known locations for clients which return no cemetery map entries.
local GRAVEYARD_CATALOG = {
  arathi = {
    { "stables", "兽栏墓地", "Stables", "马厩", "馬廄", "獸欄" },
    { "farm", "农场墓地", "Farm", "農場" },
    { "blacksmith", "铁匠铺墓地", "Blacksmith", "鐵匠鋪", "铁匠铺", "鐵匠舖" },
    { "lumber", "伐木场墓地", "Lumber Mill", "伐木場" },
    { "mine", "矿洞墓地", "Gold Mine", "Mine", "金矿", "金礦", "礦洞" },
    { "alliance", "联盟基地墓地", "Trollbane Hall", "托尔贝恩大厅", "托爾貝恩大廳" },
    { "horde", "部落基地墓地", "Defiler's Den", "污染者之穴", "污染者巢穴", "污染者之巢" },
  },
  warsong = {
    { "alliance", "联盟墓地", "Silverwing Hold", "银翼要塞", "銀翼要塞", "银翼堡垒", "銀翼堡壘" },
    { "horde", "部落墓地", "Warsong Lumber Mill", "战歌伐木场", "戰歌伐木場" },
  },
  alterac = {
    { "aid", "雷矛救援站", "Stormpike Aid Station", "雷矛救援站", "雷矛急救站" },
    { "stormpike", "雷矛墓地", "Stormpike", "雷矛" },
    { "stonehearth", "石炉墓地", "Stonehearth", "石爐" },
    { "snowfall", "雪落墓地", "Snowfall", "雪落" },
    { "iceblood", "冰血墓地", "Iceblood", "冰血" },
    { "frostwolf", "霜狼墓地", "Frostwolf", "霜狼" },
    { "relief", "霜狼救济所", "Frostwolf Relief Hut", "霜狼救济所", "霜狼救濟所" },
  },
}

local function CatalogGraveyards(mapID)
  local battleground = P.GetBattleground()
  local records = {}
  for _, definition in ipairs(battleground and GRAVEYARD_CATALOG[battleground.key] or {}) do
    local id = battleground.key .. ":" .. definition[1]
    local aliases = {}
    for index = 3, #definition do aliases[#aliases + 1] = definition[index] end
    records[id] = { id = id, name = definition[2], mapID = mapID, aliases = aliases, catalog = true }
  end
  return records
end

local function NormalizeGraveyardName(name)
  if type(name) ~= "string" then return end
  name = name:lower():gsub("%s+", ""):gsub("graveyard$", ""):gsub("墓地$", ""):gsub("墓園$", "")
  if name ~= "" then return name end
end

local function GraveyardNameMatches(entry, name)
  local normalized = NormalizeGraveyardName(name)
  if not normalized then return false end
  if normalized == NormalizeGraveyardName(entry.name) then return true end
  for _, alias in ipairs(entry.aliases or {}) do
    if normalized == NormalizeGraveyardName(alias) then return true end
  end
  return false
end

function P.GraveyardZones()
  local names = {}
  local subzone = GetSubZoneText and plain(GetSubZoneText())
  local minimap = GetMinimapZoneText and plain(GetMinimapZoneText())
  if type(subzone) == "string" and subzone ~= "" then names[#names + 1] = subzone end
  if type(minimap) == "string" and minimap ~= "" and minimap ~= subzone then names[#names + 1] = minimap end
  return names
end

local function GraveyardFromZones(graveyards)
  local match
  for _, name in ipairs(P.GraveyardZones()) do
    for _, entry in pairs(graveyards) do
      if GraveyardNameMatches(entry, name) then
        if match and match.id ~= entry.id then return nil, true end
        match = entry
      end
    end
  end
  return match
end

function P.ReadGraveyards()
  local records = {}
  local mapID = GraveyardMapID()
  if not mapID then return records, mapID end
  if not (C_DeathInfo and C_DeathInfo.GetGraveyardsForMap) then return CatalogGraveyards(mapID), mapID end
  local graveyards = plain(C_DeathInfo.GetGraveyardsForMap(mapID))
  if type(graveyards) ~= "table" then return CatalogGraveyards(mapID), mapID end
  local count = 0
  for _, raw in ipairs(graveyards) do
    count = count + 1
    local graveyard = plain(raw)
    if graveyard then
      local x, y = MapCoordinates(graveyard.position)
      local name = plain(graveyard.name)
      local poiID = plain(graveyard.areaPoiID)
      if (type(name) ~= "string" or name == "" or not x) and type(poiID) == "number" and poiID > 0
        and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIInfo then
        local poi = plain(C_AreaPoiInfo.GetAreaPOIInfo(mapID, poiID))
        if poi then
          if type(name) ~= "string" or name == "" then name = plain(poi.name) end
          if not x then x, y = MapCoordinates(poi.position) end
        end
      end
      local entry = GraveyardRecord(mapID, plain(graveyard.graveyardID), name, x, y)
      if entry then records[entry.id] = entry end
    end
  end
  if not next(records) then records = CatalogGraveyards(mapID) end
  return records, mapID, count
end

function P.MatchGraveyard(graveyards, point)
  if point.catalog then
    local match
    for _, entry in pairs(graveyards) do
      if not entry.catalog and entry.mapID == point.mapID and GraveyardNameMatches(point, entry.name) then
        if match then return nil, true end
        match = entry
      end
    end
    if match then return match end
  end
  if not point.x then return end
  local width, height
  if C_Map and C_Map.GetMapWorldSize then
    width, height = C_Map.GetMapWorldSize(point.mapID)
    width, height = plain(width), plain(height)
  end
  local radius, margin = 60, 15
  if type(width) ~= "number" or width <= 0 or type(height) ~= "number" or height <= 0 then
    width, height = 1, 1
    radius, margin = 0.025, 0.005
  end
  local nearest, secondNearest = math.huge, math.huge
  local match
  for _, graveyard in pairs(graveyards) do
    if graveyard.mapID == point.mapID and graveyard.x then
      local dx, dy = (graveyard.x - point.x) * width, (graveyard.y - point.y) * height
      local distanceSquared = dx * dx + dy * dy
      if distanceSquared < nearest then
        secondNearest, nearest, match = nearest, distanceSquared, graveyard
      elseif distanceSquared < secondNearest then
        secondNearest = distanceSquared
      end
    end
  end
  if nearest > radius * radius then return end
  if secondNearest <= (math.sqrt(nearest) + margin) ^ 2 then return nil, true end
  return match
end

function P.GraveyardPlayerPosition()
  local mapID = GraveyardMapID()
  if not mapID or not (C_Map and C_Map.GetPlayerMapPosition) then return end
  local x, y = MapCoordinates(C_Map.GetPlayerMapPosition(mapID, "player"))
  if x then return GraveyardRecord(mapID, nil, nil, x, y) end
end

function P.GraveyardReleasePosition()
  if plain(UnitIsDeadOrGhost("player")) ~= true or plain(UnitIsGhost("player")) ~= false then return end
  local mapID = GraveyardMapID()
  if not mapID or not (C_DeathInfo and C_DeathInfo.GetDeathReleasePosition) then return end
  local x, y = MapCoordinates(C_DeathInfo.GetDeathReleasePosition(mapID))
  if x then return GraveyardRecord(mapID, nil, nil, x, y) end
end

function P.NearbyGraveyard(graveyards, release)
  local point = P.GraveyardPlayerPosition()
  local source = "玩家坐标"
  if not point and release and release.mapID == GraveyardMapID() then
    point, source = release, "死亡释放坐标"
  end
  local match, ambiguous
  if point then
    match, ambiguous = P.MatchGraveyard(graveyards, point)
    if match then return match, source end
  end
  local zoneMatch, zoneAmbiguous = GraveyardFromZones(graveyards)
  if zoneMatch then return zoneMatch, "区域名称", true end
  if zoneAmbiguous or ambiguous then return nil, "墓地候选不唯一" end
  if not point then return nil, "坐标不可读且区域名称未匹配" end
  return point, source .. "：无匹配墓地，使用坐标"
end

function P.PredictGraveyard(graveyards, release)
  if release then
    local match = P.MatchGraveyard(graveyards, release)
    if match then return match end
  end

  local battleground = P.GetBattleground()
  local side = P.ResourcePlayerSide()
  if not battleground or not side then return end
  local catalog = CatalogGraveyards(battleground.map)
  local function Resolve(id)
    local entry = catalog[id]
    if entry then return graveyards[id] or P.MatchGraveyard(graveyards, entry) end
  end
  local baseID = battleground.key .. (side == 1 and ":alliance" or ":horde")
  if battleground.key == "warsong" then return Resolve(baseID) end
  if battleground.key ~= "arathi" or not P.Supports.ObjectiveTimers then return end

  local objectives = P.ReadBattlegroundObjectives(battleground)
  if not objectives then return end
  local zone = GraveyardFromZones(catalog)
  local point = release or P.GraveyardPlayerPosition()
  local byID, owned = {}, {}
  for name, objective in pairs(objectives) do
    for id, entry in pairs(catalog) do
      if GraveyardNameMatches(entry, name) then
        byID[id] = objective
        break
      end
    end
  end
  local known = 0
  for id, objective in pairs(byID) do
    if id ~= "arathi:alliance" and id ~= "arathi:horde" then
      if objective.contested or objective.owner ~= nil then known = known + 1 end
      if not objective.contested and objective.owner == side then
        local entry = Resolve(id)
        if not entry then return end
        if not point and zone and zone.id == id then return entry end
        owned[#owned + 1] = { entry = entry, x = entry.x or objective.x, y = entry.y or objective.y }
      end
    end
  end
  if known ~= 5 then return end
  if #owned == 0 then return Resolve(baseID) end
  if #owned == 1 then return owned[1].entry end

  if not point and zone then
    local objective = byID[zone.id]
    point = Resolve(zone.id)
    if not (point and point.x) then point = objective end
  end
  if not (point and point.x and point.y) then return end

  local width, height
  if C_Map and C_Map.GetMapWorldSize then
    width, height = C_Map.GetMapWorldSize(battleground.map)
    width, height = plain(width), plain(height)
  end
  local margin = 15
  if type(width) ~= "number" or width <= 0 or type(height) ~= "number" or height <= 0 then
    width, height, margin = 1, 1, 0.005
  end
  local nearest, secondNearest = math.huge, math.huge
  local match
  for _, candidate in ipairs(owned) do
    if not (candidate.x and candidate.y) then return end
    local dx, dy = (candidate.x - point.x) * width, (candidate.y - point.y) * height
    local distance = dx * dx + dy * dy
    if distance < nearest then
      secondNearest, nearest, match = nearest, distance, candidate.entry
    elseif distance < secondNearest then
      secondNearest = distance
    end
  end
  if secondNearest > (math.sqrt(nearest) + margin) ^ 2 then return match end
end

P.GraveyardMatchElapsed = P.ObjectiveMatchElapsed

local C_ChatInfo = C_ChatInfo
P.Supports.BGAnnounce = type(SecureActionButton_OnClick) == "function" and type(RegisterStateDriver) == "function"

function P.ConfigureBGAnnounceButton(button, shortcut, message)
  button:RegisterForClicks("AnyUp", "AnyDown")
  button:SetAttribute("useOnKeyDown", false)
  local command = "/bg " .. message
  if shortcut then
    button:SetAttribute("alt-type1", "macro")
    button:SetAttribute("alt-macrotext1", command)
    button:SetAttribute("shift-type1", "macro")
    button:SetAttribute("shift-macrotext1", command)
  else
    button:SetAttribute("*type1", "macro")
    button:SetAttribute("*macrotext1", command)
    button:SetAttribute("*type2", "macro")
    button:SetAttribute("*macrotext2", command)
  end
end

local GRAVEYARD_PREFIX = "NukeBoxGY1"
P.Supports.GraveyardSync = C_ChatInfo ~= nil
  and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function"
  and type(C_ChatInfo.IsAddonMessagePrefixRegistered) == "function"
  and type(C_ChatInfo.SendAddonMessage) == "function"
  and type(C_ChatInfo.InChatMessagingLockdown) == "function"

local function GraveyardSyncAllowed()
  return P.IsInBattleground() and not P.IsMatchComplete()
    and plain(C_ChatInfo.InChatMessagingLockdown()) == false
end

function P.ObserveGraveyardSync(callback)
  C_ChatInfo.RegisterAddonMessagePrefix(GRAVEYARD_PREFIX)
  if not C_ChatInfo.IsAddonMessagePrefixRegistered(GRAVEYARD_PREFIX) then return end
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("CHAT_MSG_ADDON")
  frame:SetScript("OnEvent", function(_, _, prefix, message, channel)
    if plain(prefix) ~= GRAVEYARD_PREFIX or plain(channel) ~= "INSTANCE_CHAT"
      or not GraveyardSyncAllowed() then return end
    message = plain(message)
    if type(message) ~= "string" then return end
    local id, elapsed, seconds = message:match("^(%d+):(%d+%.%d+):(%d+%.%d+)$")
    if id then callback(tonumber(id), tonumber(elapsed), tonumber(seconds)) end
  end)
end

function P.SendGraveyardSample(id, elapsed, seconds)
  if not GraveyardSyncAllowed() or not C_ChatInfo.IsAddonMessagePrefixRegistered(GRAVEYARD_PREFIX) then
    return false
  end
  local result = plain(C_ChatInfo.SendAddonMessage(GRAVEYARD_PREFIX,
    format("%d:%.3f:%.3f", id, elapsed, seconds), "INSTANCE_CHAT"))
  return result == Enum.SendAddonMessageResult.Success
end

-- "offline" | "dead" | nil; unknown (secret) counts as alive.
function P.UnitStatus(unit)
  if plain(UnitIsConnected(unit)) == false then return "offline" end
  if plain(UnitIsDeadOrGhost(unit)) == true then return "dead" end
  return nil
end

local function ScoreboardShown()
  return (PVPMatchScoreboard and PVPMatchScoreboard:IsShown())
    or (PVPMatchResults and PVPMatchResults:IsShown())
end

local SCORE_ABBREVIATION = {
  locale = "enUS",
  breakpointData = {
    { breakpoint = 1e10, significandDivisor = 1e9, fractionDivisor = 1, abbreviation = "b", abbreviationIsGlobal = false },
    { breakpoint = 1e9, significandDivisor = 1e8, fractionDivisor = 10, abbreviation = "b", abbreviationIsGlobal = false },
    { breakpoint = 1e7, significandDivisor = 1e6, fractionDivisor = 1, abbreviation = "m", abbreviationIsGlobal = false },
    { breakpoint = 1e6, significandDivisor = 1e5, fractionDivisor = 10, abbreviation = "m", abbreviationIsGlobal = false },
    { breakpoint = 1e4, significandDivisor = 1e3, fractionDivisor = 1, abbreviation = "k", abbreviationIsGlobal = false },
    { breakpoint = 1e3, significandDivisor = 1e2, fractionDivisor = 10, abbreviation = "k", abbreviationIsGlobal = false },
  },
}

function P.FormatScoreTotal(value)
  if issecretvalue and issecretvalue(value) then
    if AbbreviateNumbers then return AbbreviateNumbers(value) end
    return format("%d", value)
  elseif type(value) == "number" then
    if AbbreviateNumbers then return AbbreviateNumbers(value, SCORE_ABBREVIATION) end
    return format("%d", value)
  end
  return "—"
end

function P.FormatScoreRank(value)
  if issecretvalue and issecretvalue(value) then
    if C_StringUtil and C_StringUtil.TruncateWhenZero and C_StringUtil.WrapString then
      return C_StringUtil.WrapString(C_StringUtil.TruncateWhenZero(value), "R", "")
    end
  elseif type(value) == "number" and value > 0 then
    return format("R%d", value)
  end
end

function P.ReadScoreboard()
  if reasserting then return nil end
  if scoreFaction ~= ALL_TEAMS and not ScoreboardShown() then
    reasserting = true
    SetBattlefieldScoreFaction(ALL_TEAMS) -- fires UPDATE_BATTLEFIELD_SCORE synchronously
    reasserting = false
  end

  local count = GetNumBattlefieldScores()
  local out = {}
  local myName = P.UnitKey("player")
  for i = 1, count do
    local row = C_PvP.GetScoreInfo(i)
    if row then
      local name = plain(row.name)
      local classToken = plain(row.classToken)
      local faction = plain(row.faction)
      if type(name) == "string" and name ~= "" and type(classToken) == "string" then
        if faction ~= 0 and faction ~= 1 then faction = nil end
        if name == myName and faction ~= nil then allyFaction = faction end
        out[#out + 1] = {
          key = name,
          displayName = name,
          classToken = classToken,
          faction = faction,
          damageValue = plain(row.damageDone),
          healingValue = plain(row.healingDone),
          rankValue = plain(row.honorLevel),
          damageText = P.FormatScoreTotal(row.damageDone),
          healingText = P.FormatScoreTotal(row.healingDone),
          rankText = P.FormatScoreRank(row.honorLevel),
        }
      end
    end
  end
  if allyFaction == nil and #out > 0 and GetBattlefieldArenaFaction then
    local team = plain(GetBattlefieldArenaFaction())
    if team == 0 or team == 1 then allyFaction = team end
  end
  local hasAlly, hasEnemy = false, false
  for _, row in ipairs(out) do
    if allyFaction ~= nil and row.faction ~= nil then
      row.isEnemy = row.faction ~= allyFaction
      if row.isEnemy then hasEnemy = true else hasAlly = true end
    end
    row.faction = nil
  end
  return out, scoreFaction == ALL_TEAMS and #out == count and hasAlly and hasEnemy
end

-- Click macros --------------------------------------------------------------

function P.TargetMacro(name)
  return "/cleartarget\n/targetexact " .. name
end

function P.FocusMacro(name)
  return "/targetexact " .. name .. "\n/focus\n/targetlasttarget"
end

-- Units ---------------------------------------------------------------------

function P.GetNamePlateFrame(unit)
  return C_NamePlate.GetNamePlateForUnit(unit, false)
end

function P.IsPlayerUnit(unit)
  local v = plain(UnitIsPlayer(unit))
  if v == nil then return nil end
  return v and true or false
end

function P.UnitClassToken(unit)
  local token = plain(UnitClassBase(unit))
  if type(token) == "string" and token ~= "" then return token end
  return nil
end

function P.UnitSide(unit)
  local canAttack = plain(UnitCanAttack("player", unit))
  if canAttack == nil then return nil end
  return canAttack and "enemy" or "ally"
end

-- Visuals -------------------------------------------------------------------

function P.ClassIcon(token, texture)
  if type(token) ~= "string" then return false end
  local atlas = GetClassAtlas and GetClassAtlas(token)
  if type(atlas) == "string" and texture:SetAtlas(atlas) ~= false then
    return true
  end
  local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
  if coords then
    texture:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    return true
  end
  return false
end

function P.ClassColor(token)
  local c = type(token) == "string" and C_ClassColor.GetClassColor(token)
  if c then return c.r, c.g, c.b end
  return 0.5, 0.5, 0.5
end

-- Direct healing ticks only. Each group represents one effect across ranks.
local HOT_RANKS = {
  { 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 }, -- Renew
  { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 }, -- Rejuvenation
  { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 }, -- Regrowth
  { 33763 }, -- Lifebloom
  { 48438 }, -- Wild Growth
  { 61295 }, -- Riptide
}

-- Each row groups the learned spell and the applied effect's ranks.
local DEBUFF_RANKS = {
  WARRIOR = {
    { 1715, 7372, 7373 }, -- Hamstring
    { 772, 6546, 6547, 6548, 11572, 11573, 11574 }, -- Rend
    { 12294, 21551, 21552, 21553 }, -- Mortal Strike
    { 12323 }, -- Piercing Howl
    { 7386, 7405, 8380, 11596, 11597 }, -- Sunder Armor
    { 1160, 6190, 11554, 11555, 11556 }, -- Demoralizing Shout
  },
  ROGUE = {
    { 703, 8631, 8632, 8633, 11289, 11290 }, -- Garrote
    { 1943, 8639, 8640, 11273, 11274, 11275 }, -- Rupture
    { 408, 8643 }, -- Kidney Shot
    { 1833 }, -- Cheap Shot
    { 2094 }, -- Blind
    { 6770, 2070, 11297 }, -- Sap
  },
  PALADIN = { { 853, 5588, 5589, 10308 }, { 20066 } }, -- Hammer of Justice, Repentance
  SHAMAN = { { 8056, 8058, 10472, 10473 }, { 8050, 8052, 8053, 10447, 10448, 29228 } }, -- Frost/Flame Shock
  DRUID = {
    { 339, 1062, 5195, 5196, 9852, 9853 }, -- Entangling Roots
    { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 }, -- Moonfire
    { 1822, 1823, 1824, 9904 }, -- Rake
    { 1079, 9492, 9493, 9752, 9894, 9896 }, -- Rip
    { 770, 778, 9749, 9907 }, -- Faerie Fire
  },
  HUNTER = {
    { 5116 }, -- Concussive Shot
    { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 }, -- Serpent Sting
    { 3034, 14279, 14280 }, -- Viper Sting
    { 1130, 14323, 14324, 14325 }, -- Hunter's Mark
  },
  MAGE = {
    { 122, 865, 6131, 10230 }, -- Frost Nova
    { 118, 12824, 12825, 12826 }, -- Polymorph
    { 120, 8492, 10159, 10160, 10161 }, -- Cone of Cold
  },
  WARLOCK = {
    { 172, 6222, 6223, 7648, 11671, 11672, 25311 }, -- Corruption
    { 980, 1014, 6217, 11711, 11712, 11713 }, -- Curse of Agony
    { 1714, 11719 }, -- Curse of Tongues
    { 702, 1108, 6205, 7646, 11707, 11708 }, -- Curse of Weakness
    { 5782, 6213, 6215 }, -- Fear
  },
  PRIEST = {
    { 589, 594, 970, 992, 2767, 10892, 10893, 10894 }, -- Shadow Word: Pain
    { 8122, 8124, 10888, 10890 }, -- Psychic Scream
    { 15487 }, -- Silence
  },
}

if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
  P.TargetAuraEvent = "UNIT_AURA"
  P.TargetAuraSpellEvent = "SPELLS_CHANGED"

  local function IndexRanks(index, ranks)
    for _, id in ipairs(ranks) do index[id] = ranks[1] end
  end

  local hots = {}
  for _, ranks in ipairs(HOT_RANKS) do IndexRanks(hots, ranks) end

  local function GetKnownDebuffs()
    local debuffs = {}
    if not C_SpellBook or not C_SpellBook.IsSpellKnown then return debuffs end
    for _, ranks in ipairs(DEBUFF_RANKS[P.UnitClassToken("player")] or {}) do
      for _, id in ipairs(ranks) do
        if plain(C_SpellBook.IsSpellKnown(id)) == true then
          IndexRanks(debuffs, ranks)
          break
        end
      end
    end
    return debuffs
  end

  function P.ReadTargetAuraIcons(side, limit)
    local harmful = side == "enemy"
    local filter = harmful and "HARMFUL" or "HELPFUL"
    local wanted = harmful and GetKnownDebuffs() or hots
    local icons, seen = {}, {}
    if not next(wanted) then return icons end

    for index = 1, 255 do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", index, filter)
      if not ok then break end
      if not issecretvalue or not issecretvalue(aura) then
        if not aura then break end
        local spellID = plain(aura.spellId)
        local effect = wanted[spellID]
        local icon = effect and not seen[effect] and plain(aura.icon)
        if type(icon) == "number" and icon > 0 then
          seen[effect] = true
          icons[#icons + 1] = icon
          if #icons == limit then break end
        end
      end
    end
    return icons
  end
end

function P.HealingSpellInRange(spellID, unit)
  if not P.Supports.HealingSpellRange then return nil end
  local ok, inRange = pcall(C_Spell.IsSpellInRange, spellID, unit)
  if not ok or (issecretvalue and issecretvalue(inRange)) then return nil end
  if type(inRange) == "boolean" then return inRange end
end

function P.HealingGroupInRange(unit, spellID)
  if plain(UnitIsUnit(unit, "player")) == true then return true end
  if spellID then return P.HealingSpellInRange(spellID, unit) end
end

-- Health values are always secret: pass them straight to the widget.
function P.SetHealth(bar, unit)
  bar:SetMinMaxValues(0, UnitHealthMax(unit))
  bar:SetValue(UnitHealth(unit))
end

function P.HealthPercentText(unit)
  if not P.Supports.HealthPercentText then return nil end
  local ok, text = pcall(format, "%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
  if ok then return text end
  return nil
end

-- The index may be secret; only a nil check is done (BGEFixed RaidTargetIcon.lua).
function P.SetRaidIcon(texture, unit)
  local index = GetRaidTargetIndex(unit)
  if index then
    SetRaidTargetIconTexture(texture, index)
    return true
  end
  return false
end
