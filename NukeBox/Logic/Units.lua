local addonName, ns = ...

local P = ns.Platform
local C_Timer = C_Timer
local UnitExists = UnitExists

-- token -> enemy record currently matched to it
local tokenToRec = {}
ns.tokenToRec = tokenToRec

local function Priority(token)
  if token:find("^arena") then return 1 end
  if token:find("^nameplate") then return 2 end
  if token == "target" then return 3 end
  if token == "focus" then return 4 end
  return 9
end

local function Recompute(rec)
  local best, bestP = nil, 99
  local carrier = false
  for token in pairs(rec.units) do
    local p = Priority(token)
    if p == 1 then carrier = true end
    if p < bestP then best, bestP = token, p end
  end
  local changed = rec.unit ~= best or rec.carrier ~= carrier
  rec.unit = best
  rec.carrier = carrier
  if changed and ns.UI_OnBindingChanged then ns.UI_OnBindingChanged(rec) end
end

function ns.Units_Unbind(token)
  local rec = tokenToRec[token]
  if not rec then return end
  tokenToRec[token] = nil
  rec.units[token] = nil
  Recompute(rec)
end

-- Returns true when the token resolved to an enemy record.
function ns.Units_Bind(token)
  local key = P.UnitKey(token)
  local rec = key and ns.players[key]
  if rec and not rec.isEnemy then rec = nil end
  local old = tokenToRec[token]
  if old == rec then return rec ~= nil end
  if old then ns.Units_Unbind(token) end
  if not rec then return false end
  tokenToRec[token] = rec
  rec.units[token] = true
  Recompute(rec)
  return true
end

-- Forever may fire NAME_PLATE_UNIT_ADDED before unit data is ready: retry once.
function ns.Units_BindWithRetry(token)
  if ns.Units_Bind(token) then return end
  C_Timer.After(0.1, function()
    if UnitExists(token) then ns.Units_Bind(token) end
  end)
end

function ns.Units_Forget(rec)
  for token in pairs(rec.units) do tokenToRec[token] = nil end
  wipe(rec.units)
  rec.unit = nil
  rec.carrier = false
end

function ns.Units_RescanCarriers()
  local list = P.CarrierUnits
  if not (P.Supports.CarrierUnits and list) then return end
  for i = 1, #list do
    local token = list[i]
    if UnitExists(token) then ns.Units_Bind(token) else ns.Units_Unbind(token) end
  end
end

-- Re-resolve every token after a roster change.
function ns.Units_RescanAll()
  for token in pairs(tokenToRec) do ns.Units_Unbind(token) end
  ns.Units_RescanCarriers()
  for i = 1, 100 do -- AV can exceed 40 visible plates
    local token = "nameplate" .. i
    if UnitExists(token) then ns.Units_Bind(token) end
  end
  if UnitExists("target") then ns.Units_Bind("target") end
  if UnitExists("focus") then ns.Units_Bind("focus") end
end

function ns.Units_RecForToken(token)
  return tokenToRec[token]
end
