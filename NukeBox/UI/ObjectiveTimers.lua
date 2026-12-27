local addonName, ns = ...

local P = ns.Platform
local ROW_HEIGHT = 18
local MIN_RESOURCE_WIDTH = 220
local MATCH_TIME_TOLERANCE = 3
local frame, defaultAnchor
local GROUP_LABELS = {
  hordeGraveyard = "部落 · 墓地", hordeTower = "部落 · 哨塔／碉堡",
  allianceGraveyard = "联盟 · 墓地", allianceTower = "联盟 · 哨塔／碉堡",
  neutralGraveyard = "中立 · 墓地",
}
local GROUP_ORDER = { hordeGraveyard = 1, hordeTower = 2, allianceGraveyard = 3, allianceTower = 4, neutralGraveyard = 5 }
local WARSONG_HUTS = {
  { side = "alliance", kind = "restoration", name = "联盟侧恢复屋", seconds = 20 },
  { side = "alliance", kind = "berserking", name = "联盟侧狂暴屋", seconds = 120 },
  { side = "horde", kind = "restoration", name = "部落侧恢复屋", seconds = 20 },
  { side = "horde", kind = "berserking", name = "部落侧狂暴屋", seconds = 120 },
}

local function ByDeadline(a, b)
  if a.group ~= b.group then
    return (GROUP_ORDER[a.group] or 0) < (GROUP_ORDER[b.group] or 0)
  end
  local first, second = a.deadline or math.huge, b.deadline or math.huge
  if first ~= second then return first < second end
  return a.name < b.name
end

local function FormatTime(entry, now)
  local seconds = math.ceil(entry.deadline - now)
  return string.format("%s%d:%02d", entry.estimated and "~" or "", math.floor(seconds / 60), seconds % 60)
end

local function RestoreCountdowns(state, saved, started, elapsed, now)
  if math.abs(saved.started - started) > MATCH_TIME_TOLERANCE or elapsed + MATCH_TIME_TOLERANCE < saved.elapsed then
    return
  end
  for name, entry in pairs(saved.timers) do
    local current = state[name]
    if entry.expires > elapsed and (not current or (current.contested and not current.deadline)) then
      state[name] = {
        name = name, contested = true, attacker = entry.attacker, group = entry.group,
        deadline = now + entry.expires - elapsed, estimated = entry.estimated,
      }
    end
  end
end

local function SaveCountdowns(key, started, elapsed, now, active)
  local timers = {}
  for _, entry in ipairs(active) do
    if entry.deadline then
      timers[entry.name] = {
        expires = elapsed + entry.deadline - now, estimated = entry.estimated,
        attacker = entry.attacker, group = entry.group,
      }
    end
  end
  NukeBoxDB.objectiveTimers.resume = next(timers)
    and { key = key, started = started, elapsed = elapsed, timers = timers } or nil
end

local function CreateRow(parent, index)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -23 - (index - 1) * ROW_HEIGHT)
  row:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  local time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  button:SetSize(55, ROW_HEIGHT)
  button:SetPoint("RIGHT")
  button:SetText("发送")
  button:Disable()
  local shortcut = CreateFrame("Frame", nil, row)
  shortcut:SetPoint("TOPLEFT")
  shortcut:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", -1, 0)
  row.shortcut = shortcut
  row.announce = button
  time:SetPoint("RIGHT", button, "LEFT", -5, 0)
  time:SetWidth(52)
  time:SetJustifyH("RIGHT")
  local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  name:SetPoint("LEFT")
  name:SetPoint("RIGHT", time, "LEFT", -5, 0)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name, row.time = name, time
  return row
end

local function CreateTacticalKeypad(parent, announce)
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetHeight(134)
  local selected, groups = {}, {}
  local actions = {
    { "进攻", { 0.3, 1, 0.4 } }, { "防守", { 0.4, 0.75, 1 } },
    { "支援", { 1, 0.65, 0.2 } }, { "敌情", { 1, 0.35, 0.35 } },
  }
  local preview = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  preview:SetPoint("TOPLEFT", 0, -87)
  preview:SetPoint("RIGHT")
  preview:SetJustifyH("LEFT")
  local send = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  send:SetSize(76, 22)
  send:SetPoint("BOTTOMRIGHT")
  send:SetText("发送")
  send:Disable()

  local function Update()
    local base, action, number = selected.base, selected.action, selected.number
    local message
    if base and action then
      if action == "进攻" then message = "集中进攻" .. base .. "！"
      elseif action == "防守" then message = "注意防守" .. base .. "！"
      elseif action == "支援" then message = base .. "急需支援！"
      elseif number == "大量" then message = base .. "发现大量敌人！"
      elseif number then message = base .. "有" .. number .. "名敌人！"
      else message = base .. "发现敌人！" end
    end
    for key, buttons in pairs(groups) do
      for _, button in ipairs(buttons) do
        if selected[key] == button.value then button:LockHighlight()
        else button:UnlockHighlight() end
      end
    end
    preview:SetText(message or "请选择据点和战术")
    announce:Set(send, message)
    announce.Refresh()
  end

  local function AddGroup(key, values, y)
    local buttons = {}
    groups[key] = buttons
    for index, item in ipairs(values) do
      local value, color = item[1], item[2]
      local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
      button:SetSize(52, 23)
      button:SetPoint("TOPLEFT", panel, "TOPLEFT", (index - 1) * 54, y)
      button:SetText(value)
      if color then button:GetFontString():SetTextColor(unpack(color)) end
      button.value = value
      buttons[index] = button
      button:SetScript("OnClick", function()
        if selected[key] == value then selected[key] = nil
        else selected[key] = value end
        if key == "number" and selected.number then selected.action = "敌情" end
        if selected.action ~= "敌情" then selected.number = nil end
        Update()
      end)
    end
  end
  AddGroup("base", { { "兽栏" }, { "农场" }, { "铁匠铺" }, { "伐木场" }, { "金矿" } }, 0)
  AddGroup("number", { { "1" }, { "2" }, { "3" }, { "4" }, { "大量" } }, -28)
  AddGroup("action", actions, -56)
  local clear = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  clear:SetSize(76, 22)
  clear:SetPoint("BOTTOMLEFT")
  clear:SetText("清空")
  function panel:Reset()
    wipe(selected)
    Update()
  end
  clear:SetScript("OnClick", function() panel:Reset() end)
  panel:Reset()
  panel:Hide()
  return panel
end

function ns.ObjectiveTimers_ApplyPosition()
  if not frame then return end
  local point = NukeBoxDB.objectiveTimers.point
  frame:ClearAllPoints()
  if point then
    frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    frame:SetPoint("TOP", defaultAnchor, "BOTTOM", 0, -34)
  end
end

function ns.ObjectiveTimers_ApplyVisibility()
  if frame then
    local battleground = frame.hasActiveObjectives and P.GetObjectiveBattleground()
    local config = battleground and NukeBoxDB.battlegrounds[battleground.key]
    frame:SetShown(not not (battleground and NukeBoxDB.objectiveTimers.enabled and (not config or config.objectives)))
  end
end

function ns.ObjectiveTimers_Init(anchor)
  defaultAnchor = anchor
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetWidth(248)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  ns.ObjectiveTimers_ApplyPosition()
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  local handle = CreateFrame("Frame", nil, frame)
  handle:SetPoint("TOPLEFT")
  handle:SetPoint("TOPRIGHT")
  handle:SetHeight(23)
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  local moving
  local function StopMoving()
    if not moving then return end
    moving = false
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false)
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    NukeBoxDB.objectiveTimers.point = { point, relativePoint, x, y }
  end
  handle:SetScript("OnDragStart", function()
    moving = true
    frame:StartMoving()
  end)
  handle:SetScript("OnDragStop", StopMoving)
  frame:SetScript("OnHide", function()
    StopMoving()
  end)
  local heading = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  heading:SetPoint("TOPLEFT", 8, -5)
  local measure = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  measure:Hide()
  frame:Hide()
  local announce = ns.BGAnnounce_Create(frame)
  local keypad = CreateTacticalKeypad(frame, announce)

  local ticker
  local currentBattleground
  local rows, state = {}, {}
  local active = {}
  local pendingRestore = NukeBoxDB.objectiveTimers.resume
  local enteredWorld = false
  local strategy = ns.BGStrategy_Create()
  local hutDeadlines, lastPickup = {}, {}
  local Refresh

  local function DisplayRow(index, name, time, entry, message, hut)
    local row = rows[index] or CreateRow(frame, index)
    rows[index] = row
    row.entry = entry
    row.name:SetText(name)
    if entry then
      row.name:SetTextColor(1, 1, 1)
    else
      row.name:SetTextColor(1, 0.82, 0)
    end
    row.time:SetText(time)
    local canAnnounce = entry ~= nil or message ~= nil
    local hasButton = canAnnounce or hut ~= nil
    row.announce:SetShown(canAnnounce)
    if hut and not row.pickup then
      local pickup = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
      pickup:SetAllPoints(row.announce)
      pickup:SetText("已拾取")
      pickup:SetScript("OnClick", function(self)
        if not currentBattleground or currentBattleground.key ~= "warsong"
          or P.GetObjectiveBattleground() ~= currentBattleground then return end
        hutDeadlines[self.hut] = GetTime() + self.hut.seconds
        Refresh()
      end)
      row.pickup = pickup
    end
    if row.pickup then
      row.pickup.hut = hut
      row.pickup:SetShown(hut ~= nil)
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT")
    if time ~= "" then
      row.name:SetPoint("RIGHT", row.time, "LEFT", -5, 0)
    elseif hasButton then
      row.name:SetPoint("RIGHT", row.announce, "LEFT", -5, 0)
    else
      row.name:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    end
    measure:SetText(name)
    row.requiredWidth = math.ceil(measure:GetStringWidth()) + 21
      + (hasButton and 55 or 0) + (time ~= "" and 57 or 0)
    message = message or (entry and entry.deadline and entry.name .. " " .. time or nil)
    announce:Set(row.announce, message)
    announce:Set(row.shortcut, message, true)
    row:Show()
  end

  Refresh = function()
    local battleground = P.GetObjectiveBattleground()
    if battleground ~= currentBattleground then
      currentBattleground = battleground
      bg:SetColorTexture(0.04, 0.05, 0.07, battleground and battleground.key == "warsong" and 1 or 0.85)
      keypad:Hide()
      keypad:Reset()
      wipe(state)
      wipe(hutDeadlines)
      wipe(lastPickup)
      if P.WarsongBuffEvent then
        if battleground and battleground.key == "warsong" then
          frame:RegisterUnitEvent(P.WarsongBuffEvent, "player")
        else
          frame:UnregisterEvent(P.WarsongBuffEvent)
        end
      end
      strategy = ns.BGStrategy_Create()
      if battleground then heading:SetText(battleground.title) end
    end
    if not battleground then
      if ticker then ticker:Cancel() end
      ticker = nil
      pendingRestore = nil
      NukeBoxDB.objectiveTimers.resume = nil
      frame.hasActiveObjectives = false
      ns.ObjectiveTimers_ApplyVisibility()
      return
    end

    local now = GetTime()
    local elapsed = P.ObjectiveMatchElapsed()
    local started = elapsed and (GetServerTime() - elapsed)
    if pendingRestore then
      if pendingRestore.key ~= battleground.key then
        pendingRestore = nil
        NukeBoxDB.objectiveTimers.resume = nil
      elseif elapsed then
        RestoreCountdowns(state, pendingRestore, started, elapsed, now)
        pendingRestore = nil
      end
    end
    local snapshot = battleground.duration and P.ReadBattlegroundObjectives(battleground)
    if snapshot then
      local nextState = {}
      for name, objective in pairs(snapshot) do
        local previous = state[name]
        local entry = {
          name = name, contested = objective.contested, attacker = objective.attacker, group = objective.group, owner = objective.owner,
        }
        if objective.seconds then
          entry.deadline = now + objective.seconds
        elseif objective.contested and previous then
          if not previous.contested or (previous.attacker and objective.attacker
            and previous.attacker ~= objective.attacker) then
            entry.deadline = now + battleground.duration
            entry.estimated = true
          else
            entry.deadline, entry.estimated = previous.deadline, previous.estimated
          end
        end
        nextState[name] = entry
      end
      state = nextState
    end

    wipe(active)
    for _, entry in pairs(state) do
      if entry.contested then
        if entry.deadline and entry.deadline <= now then entry.deadline = nil end
        active[#active + 1] = entry
      end
    end
    if elapsed then SaveCountdowns(battleground.key, started, elapsed, now, active) end
    table.sort(active, ByDeadline)
    local count, lastGroup = 0, nil
    local resourceMap = battleground.key == "arathi" or battleground.key == "darkspear"

    if battleground.key == "warsong" then
      for _, hut in ipairs(WARSONG_HUTS) do
        local deadline = hutDeadlines[hut]
        local time = "未知"
        if deadline then
          time = deadline > now and FormatTime({ deadline = deadline, estimated = true }, now) or "预计可用"
        end
        count = count + 1
        DisplayRow(count, hut.name, time, nil, nil, hut)
      end
      for _, side in ipairs({
        { name = "我方旗手", color = { 0.45, 1, 0.62 } },
        { name = "敌方旗手", color = { 1, 0.55, 0.55 } },
      }) do
        for _, route in ipairs({ "墓地", "中路", "斜坡" }) do
          count = count + 1
          local message = side.name .. "从" .. route .. "出来了！"
          DisplayRow(count, message, "", nil, message)
          rows[count].name:SetTextColor(unpack(side.color))
        end
        for floor = 1, 3 do
          count = count + 1
          local message = side.name .. "在" .. floor .. "楼！"
          DisplayRow(count, message, "", nil, message)
          rows[count].name:SetTextColor(unpack(side.color))
        end
      end
    elseif resourceMap then
      for _, item in ipairs(strategy(battleground, snapshot and state or {}, now)) do
        count = count + 1
        DisplayRow(count, item.text, "", nil, item.message)
      end
      local all = {}
      for _, entry in pairs(state) do
        if battleground.key ~= "arathi" or entry.contested then
          all[#all + 1] = entry
        end
      end
      table.sort(all, function(a, b) return a.name < b.name end)
      for _, entry in ipairs(all) do
        local side = entry.attacker or entry.owner
        local label = ({ [0] = "中立", "联盟", "部落" })[side] or "未知"
        if entry.contested then label = label .. "争夺" end
        local time = entry.deadline and FormatTime(entry, now) or (entry.contested and "—" or "")
        count = count + 1
        local message = side ~= nil and entry.name .. " " .. label .. (time ~= "" and " " .. time or "") or nil
        DisplayRow(count, entry.name .. " · " .. label, time, entry, message)
      end
      if battleground.key == "darkspear" then
        local bases = { "营地", "废墟", "哨塔", "沉船海湾" }
        local callouts = {
          { format = "我方旗手前往%s交旗！", color = { 0.3, 1, 0.4 } },
          { format = "敌方旗手正前往%s！", color = { 1, 0.35, 0.35 } },
          { format = "%s发现敌人，请速支援！", color = { 1, 0.65, 0.2 } },
        }
        for _, callout in ipairs(callouts) do
          for _, base in ipairs(bases) do
            count = count + 1
            local message = string.format(callout.format, base)
            DisplayRow(count, message, "", nil, message)
            rows[count].name:SetTextColor(unpack(callout.color))
          end
        end
      end
    else
      for _, entry in ipairs(active) do
        if entry.group ~= lastGroup then
          count = count + 1
          DisplayRow(count, GROUP_LABELS[entry.group], "")
          lastGroup = entry.group
        end
        count = count + 1
        DisplayRow(count, entry.name, entry.deadline and FormatTime(entry, now) or "—", entry)
      end
    end
    for index = count + 1, #rows do rows[index]:Hide() end
    local width = 248
    if resourceMap or battleground.key == "warsong" then
      width = math.max(MIN_RESOURCE_WIDTH, math.ceil(heading:GetStringWidth()) + 16)
      for index = 1, count do width = math.max(width, rows[index].requiredWidth) end
      width = math.ceil(width / 8) * 8
    end
    local keypadHeight = 0
    if battleground.key == "arathi" then
      width = math.max(width, 288)
      keypad:ClearAllPoints()
      keypad:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -28 - count * ROW_HEIGHT)
      keypad:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
      keypad:Show()
      keypadHeight = keypad:GetHeight() + 5
    else
      keypad:Hide()
    end
    if frame:GetWidth() ~= width then frame:SetWidth(width) end
    frame:SetHeight(28 + count * ROW_HEIGHT + keypadHeight)
    frame.hasActiveObjectives = count > 0
    ns.ObjectiveTimers_ApplyVisibility()
    announce.Refresh()
  end

  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("PVP_MATCH_STATE_CHANGED")
  frame:RegisterEvent(P.ObjectiveUpdateEvent)
  frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then enteredWorld = true end
    if not enteredWorld then return end
    if event == P.WarsongBuffEvent then
      if not currentBattleground or currentBattleground.key ~= "warsong"
        or P.GetObjectiveBattleground() ~= currentBattleground then return end
      local now = GetTime()
      local changed = false
      for _, kind in ipairs({ "restoration", "berserking" }) do
        local side, started = P.ReadWarsongBuffPickup(currentBattleground, kind, now)
        if side and (not lastPickup[kind] or started > lastPickup[kind] + 0.1) then
          lastPickup[kind] = started
          for _, hut in ipairs(WARSONG_HUTS) do
            if hut.kind == kind and hut.side == side then
              hutDeadlines[hut] = math.max(hutDeadlines[hut] or 0, started + hut.seconds)
              changed = true
              break
            end
          end
        end
      end
      if not changed then return end
    end
    Refresh()
    if not ticker and currentBattleground then
      ticker = C_Timer.NewTicker(1, Refresh)
    end
  end)
end
