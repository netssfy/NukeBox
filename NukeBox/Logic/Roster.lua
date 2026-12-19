local addonName, ns = ...

local P = ns.Platform
local sort, wipe = table.sort, wipe

ns.L = ns.L or {}
ns.L.classShort = {
  WARRIOR = "战", MAGE = "法", PRIEST = "牧", DRUID = "德", SHAMAN = "萨",
  HUNTER = "猎", ROGUE = "贼", WARLOCK = "术", PALADIN = "骑",
}

-- ns.players[key] = { key, name, classToken, isEnemy, seen, unit, units, carrier }
ns.players = {}
ns.enemyOrder = {}

local generation = 0

local function byClassThenName(a, b)
  if a.classToken ~= b.classToken then return a.classToken < b.classToken end
  return a.name < b.name
end

local function ScoreSortValue(rec, key)
  local scored = rec.test and rec or ns.players[rec.key]
  if not scored then return nil, true end
  local value = scored[key]
  if type(value) == "number" then
    return value, not scored.test and scored.seen ~= generation
  end
  return scored.lastScores and scored.lastScores[key], true
end

-- Retain the last readable values for sorting during temporary score restrictions.
function ns.Roster_SortedList(list, key, descending)
  local result, values = {}, {}
  local limited = false
  local available = 0
  for i, rec in ipairs(list) do
    result[i] = rec
    if key ~= "class" then
      local value, unavailable = ScoreSortValue(rec, key)
      values[rec] = value
      if value ~= nil then available = available + 1 end
      limited = limited or unavailable
    end
  end
  sort(result, function(a, b)
    if key == "class" then
      local ca, cb = a.classToken, b.classToken
      if ca ~= cb then
        if ca == nil then return false end
        if cb == nil then return true end
        if descending then return ca > cb end
        return ca < cb
      end
    else
      local va, vb = values[a], values[b]
      if va ~= vb then
        if va == nil then return false end
        if vb == nil then return true end
        if descending then return va > vb end
        return va < vb
      end
    end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  return result, limited, available
end

-- Returns true when the enemy list (membership or order) changed.
function ns.Roster_Refresh()
  local rows, canPrune = P.ReadScoreboard()
  if not rows then return false end

  generation = generation + 1
  local changed = false
  for i = 1, #rows do
    local r = rows[i]
    local rec = ns.players[r.key]
    if not rec then
      rec = { key = r.key, units = {} }
      ns.players[r.key] = rec
      changed = true
    elseif rec.classToken ~= r.classToken or (r.isEnemy ~= nil and rec.isEnemy ~= r.isEnemy) then
      changed = true
    end
    rec.name = r.displayName
    rec.classToken = r.classToken
    if r.isEnemy ~= nil then rec.isEnemy = r.isEnemy end
    rec.lastScores = rec.lastScores or {}
    for _, key in ipairs({ "damageValue", "healingValue", "rankValue" }) do
      local value = r[key]
      rec[key] = value
      if type(value) == "number" then rec.lastScores[key] = value end
    end
    rec.damageText = r.damageText
    rec.healingText = r.healingText
    rec.rankText = r.rankText
    rec.seen = generation
  end

  if canPrune then
    for key, rec in pairs(ns.players) do
      if rec.seen ~= generation then
        ns.Units_Forget(rec)
        ns.players[key] = nil
        changed = true
      end
    end
  end

  if changed then
    local order = ns.enemyOrder
    wipe(order)
    for _, rec in pairs(ns.players) do
      if rec.isEnemy then order[#order + 1] = rec end
    end
    sort(order, byClassThenName)
  end
  return changed
end

function ns.Roster_Reset()
  for _, rec in pairs(ns.players) do ns.Units_Forget(rec) end
  wipe(ns.players)
  wipe(ns.enemyOrder)
  P.ResetMatch()
end

-- "3战 2法 ..." summary, sorted by count.
function ns.Roster_ClassSummary(list)
  local counts, tokens = {}, {}
  for i = 1, #list do
    local t = list[i].classToken
    if t then
      if not counts[t] then tokens[#tokens + 1] = t end
      counts[t] = (counts[t] or 0) + 1
    end
  end
  sort(tokens, function(a, b)
    if counts[a] ~= counts[b] then return counts[a] > counts[b] end
    return a < b
  end)
  local parts = {}
  for i = 1, #tokens do
    local t = tokens[i]
    local r, g, b = P.ClassColor(t)
    local label = ns.L.classShort[t] or t:sub(1, 1)
    parts[i] = string.format("|cff%02x%02x%02x%d%s|r", r * 255, g * 255, b * 255, counts[t], label)
  end
  return table.concat(parts, " ")
end
