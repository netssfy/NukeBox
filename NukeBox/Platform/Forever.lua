local addonName, ns = ...

local IS_FOREVER = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
if not IS_FOREVER then return end

local P = ns.Platform

local issecretvalue = issecretvalue
local pcall, type, format = pcall, type, string.format
local UnitExists, UnitIsPlayer, UnitName = UnitExists, UnitIsPlayer, UnitName
local UnitClassBase, UnitCanAttack, UnitGUID = UnitClassBase, UnitCanAttack, UnitGUID
local UnitHealth, UnitHealthMax, UnitHealthPercent = UnitHealth, UnitHealthMax, UnitHealthPercent
local UnitCastingInfo, UnitChannelInfo = UnitCastingInfo, UnitChannelInfo
local UnitIsConnected, UnitIsDeadOrGhost = UnitIsConnected, UnitIsDeadOrGhost
local UnitCastingDuration, UnitChannelDuration = UnitCastingDuration, UnitChannelDuration
local GetRaidTargetIndex, SetRaidTargetIconTexture = GetRaidTargetIndex, SetRaidTargetIconTexture
local IsInInstance, GetInstanceInfo = IsInInstance, GetInstanceInfo
local IsInRaid, GetNumGroupMembers = IsInRaid, GetNumGroupMembers
local GetNumBattlefieldScores, SetBattlefieldScoreFaction = GetNumBattlefieldScores, SetBattlefieldScoreFaction
local RequestBattlefieldScoreData = RequestBattlefieldScoreData
local C_PvP, C_NamePlate, C_ClassColor = C_PvP, C_NamePlate, C_ClassColor

P.client = "forever"
P.Supports.CarrierUnits = true
P.Supports.CastDuration = UnitCastingDuration ~= nil and UnitChannelDuration ~= nil
P.Supports.HealthPercentText = UnitHealthPercent ~= nil and CurveConstants ~= nil and CurveConstants.ScaleTo100 ~= nil
P.Supports.FriendlyNameplates = true -- flipped to false at runtime by Markers
P.NameplateCVars = { enemies = "nameplateShowEnemies", allies = "nameplateShowFriendlyPlayers" }
-- arena1 = Horde-team carrier, arena2 = Alliance-team carrier (BGEFixed ObjectiveAndRespawn.lua 212-213).
P.CarrierUnits = { "arena1", "arena2" }

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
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

-- Own faction from the scoreboard, corroborated by >= 2 raid members
-- (BGEFixed Main.lua 4069-4130). Never guess: until confirmed the roster is empty.
local function ResolveAllyFaction()
  local ok, me = pcall(C_PvP.GetScoreInfoByPlayerGuid, UnitGUID("player"))
  if not ok or not me then return nil end
  local myFaction, myName = plain(me.faction), plain(me.name)
  if myFaction == nil or type(myName) ~= "string" then return nil end

  local peers = {}
  local n = P.GroupSize()
  for i = 1, n do
    local key = P.UnitKey("raid" .. i)
    if key and key ~= myName then peers[key] = true end
  end
  local need = n >= 3 and 2 or 1
  local agreed = 0
  for i = 1, GetNumBattlefieldScores() do
    local row = C_PvP.GetScoreInfo(i)
    local name = row and plain(row.name)
    local faction = row and plain(row.faction)
    if type(name) == "string" and faction ~= nil and peers[name] then
      if faction ~= myFaction then return nil end
      agreed = agreed + 1
      if agreed >= need then return myFaction end
    end
  end
  return nil
end

function P.ReadScoreboard()
  if reasserting then return nil end
  if scoreFaction ~= ALL_TEAMS and not ScoreboardShown() then
    reasserting = true
    SetBattlefieldScoreFaction(ALL_TEAMS) -- fires UPDATE_BATTLEFIELD_SCORE synchronously
    reasserting = false
    return nil
  end
  if scoreFaction ~= ALL_TEAMS then return nil end

  if allyFaction == nil then allyFaction = ResolveAllyFaction() end
  if allyFaction == nil then return nil end

  local out = {}
  for i = 1, GetNumBattlefieldScores() do
    local row = C_PvP.GetScoreInfo(i)
    if row then
      local name = plain(row.name)
      local classToken = plain(row.classToken)
      local faction = plain(row.faction)
      if type(name) == "string" and name ~= "" and type(classToken) == "string" and faction ~= nil then
        out[#out + 1] = {
          key = name,
          displayName = name,
          classToken = classToken,
          isEnemy = faction ~= allyFaction,
        }
      end
    end
  end
  return out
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

-- Pattern from BGEFixed CastBar.lua 209-233. Branching on the cast name
-- mirrors BGEFixed; whether it may be secret here is [待验证].
function P.CastInfo(unit)
  if not P.Supports.CastDuration then return nil end
  local name, text, texture, _, _, isTradeSkill = UnitCastingInfo(unit)
  if name then
    if isTradeSkill then return nil end
    return UnitCastingDuration(unit), Enum.StatusBarTimerDirection.ElapsedTime, text, texture, false
  end
  name, text, texture, _, _, isTradeSkill = UnitChannelInfo(unit)
  if not name or isTradeSkill then return nil end
  return UnitChannelDuration(unit), Enum.StatusBarTimerDirection.RemainingTime, text, texture, true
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
