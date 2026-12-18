local addonName, ns = ...

local P = ns.Platform
local sort, wipe = table.sort, wipe

-- Ally records are rebuilt on every GROUP_ROSTER_UPDATE: raidN changes on regroup.
ns.allies = {}
local byUnit = {}

local function byClassThenName(a, b)
  local ca, cb = a.classToken or "~", b.classToken or "~"
  if ca ~= cb then return ca < cb end
  return a.name < b.name
end

local function Configure(row, rec)
  row:SetAttribute("type1", "target")
  row:SetAttribute("unit", rec.unit)
  row:SetAttribute("type2", nil)
  row:SetAttribute("macrotext1", nil)
  row:SetAttribute("macrotext2", nil)
end

function ns.Allies_Init()
  local panel = ns.Panel_Create("allies", "己方")
  panel.Configure = Configure
  ns.allyPanel = panel
end

function ns.Allies_Rebuild()
  local panel = ns.allyPanel
  if not panel or not NukeBoxDB.allies.enabled or ns.testMode then return end
  local list = ns.allies
  local previous = {}
  for _, rec in ipairs(list) do previous[rec.unit] = rec end
  wipe(list)
  wipe(byUnit)
  for i = 1, P.GroupSize() do
    local unit = "raid" .. i
    local key = P.UnitKey(unit)
    if key then
      local scored = ns.players[key]
      local rec = previous[unit]
      if not rec or rec.key ~= key then
        rec = { key = key, name = key, unit = unit, units = {}, isAlly = true }
      end
      rec.classToken = P.UnitClassToken(unit) or (scored and scored.classToken)
      list[#list + 1] = rec
      byUnit[unit] = rec
    end
  end
  sort(list, byClassThenName)
  ns.Panel_EnsureRows(panel, math.max(P.BattlegroundSize(), #list))
  ns.Panel_SetList(panel, list)
end

function ns.Allies_RecForUnit(unit)
  return byUnit[unit]
end

function ns.Allies_Clear()
  wipe(ns.allies)
  wipe(byUnit)
  if ns.allyPanel then ns.Panel_SetList(ns.allyPanel, ns.allies) end
end
