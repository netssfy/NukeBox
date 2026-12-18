local addonName, ns = ...

local P = ns.Platform
local ROW_HEIGHT = 18
local MATCH_TIME_TOLERANCE = 3
local frame, defaultAnchor
local GROUP_LABELS = {
  hordeGraveyard = "部落 · 墓地", hordeTower = "部落 · 哨塔／碉堡",
  allianceGraveyard = "联盟 · 墓地", allianceTower = "联盟 · 哨塔／碉堡",
  neutralGraveyard = "中立 · 墓地",
}
local GROUP_ORDER = { hordeGraveyard = 1, hordeTower = 2, allianceGraveyard = 3, allianceTower = 4, neutralGraveyard = 5 }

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

local function CreateRow(parent, index, onAnnounce)
  local row = CreateFrame(P.Supports.ObjectiveChat and "Button" or "Frame", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -23 - (index - 1) * ROW_HEIGHT)
  row:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  local time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if P.Supports.ObjectiveChat then
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function()
      if IsAltKeyDown() or IsShiftKeyDown() then onAnnounce(row.entry) end
    end)
    local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(55, ROW_HEIGHT)
    button:SetPoint("RIGHT")
    button:SetText("发副本")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton) onAnnounce(row.entry, mouseButton == "RightButton") end)
    row.announce = button
    time:SetPoint("RIGHT", button, "LEFT", -5, 0)
  else
    time:SetPoint("RIGHT")
  end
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
  local copyBox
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
    if copyBox then copyBox:GetParent():Hide() end
  end)
  local heading = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  heading:SetPoint("TOPLEFT", 8, -5)
  frame:Hide()

  local ticker
  local currentBattleground
  local rows, state = {}, {}
  local active = {}
  local pendingRestore = NukeBoxDB.objectiveTimers.resume
  local enteredWorld = false

  local function ShowCopyBox(command)
    if not copyBox then
      local panel = CreateFrame("Frame", nil, frame)
      panel:SetSize(400, 66)
      panel:SetPoint("CENTER", UIParent, "CENTER", 0, 95)
      panel:SetFrameStrata("DIALOG")
      local background = panel:CreateTexture(nil, "BACKGROUND")
      background:SetAllPoints()
      background:SetColorTexture(0.04, 0.05, 0.07, 0.97)
      local help = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      help:SetPoint("TOP", 0, -10)
      help:SetText("Ctrl+C 复制，Esc 关闭，再粘贴到游戏聊天框发送")
      copyBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
      copyBox:SetSize(366, 24)
      copyBox:SetPoint("TOP", 0, -30)
      copyBox:SetAutoFocus(false)
      local function Close(self)
        self:ClearFocus()
        panel:Hide()
      end
      copyBox:SetScript("OnEscapePressed", Close)
      copyBox:SetScript("OnEnterPressed", Close)
      panel:SetScript("OnHide", function() copyBox:ClearFocus() end)
    end
    copyBox:SetText(command)
    copyBox:GetParent():Show()
    copyBox:SetFocus()
    copyBox:HighlightText()
  end

  local function Announce(entry, copyOnly)
    if not entry or currentBattleground ~= P.GetObjectiveBattleground() then return end
    local now = GetTime()
    if not entry.deadline or entry.deadline <= now then
      ns.Print("该资源点没有可发送的剩余时间。")
      return
    end
    local message = entry.name .. " " .. FormatTime(entry, now)
    if copyOnly then
      ShowCopyBox("/i " .. message)
      return
    end
    local result = P.SendObjectiveChat(message)
    if result == "noInstance" then
      ns.Print("当前没有副本频道。")
    elseif result == "draft" then
      ns.Print("已填入副本聊天框，按回车发送。")
    elseif result == "blocked" then
      ShowCopyBox("/i " .. message)
    end
  end

  local function DisplayRow(index, name, time, entry)
    local row = rows[index] or CreateRow(frame, index, Announce)
    rows[index] = row
    row.entry = entry
    row.name:SetText(name)
    if entry then
      row.name:SetTextColor(1, 1, 1)
    else
      row.name:SetTextColor(1, 0.82, 0)
    end
    row.time:SetText(time)
    if row.announce then
      row.announce:SetShown(entry ~= nil)
      local canAnnounce = entry ~= nil and entry.deadline ~= nil
      row.announce:SetEnabled(canAnnounce)
      row:EnableMouse(canAnnounce)
    end
    row:Show()
  end

  local function Refresh()
    local battleground = P.GetObjectiveBattleground()
    if battleground ~= currentBattleground then
      currentBattleground = battleground
      wipe(state)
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
    local snapshot = P.ReadBattlegroundObjectives(battleground)
    if snapshot then
      local nextState = {}
      for name, objective in pairs(snapshot) do
        local previous = state[name]
        local entry = {
          name = name, contested = objective.contested, attacker = objective.attacker, group = objective.group,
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
    for _, entry in ipairs(active) do
      if entry.group ~= lastGroup then
        count = count + 1
        DisplayRow(count, GROUP_LABELS[entry.group], "")
        lastGroup = entry.group
      end
      count = count + 1
      DisplayRow(count, entry.name, entry.deadline and FormatTime(entry, now) or "—", entry)
    end
    for index = count + 1, #rows do rows[index]:Hide() end
    frame:SetHeight(28 + count * ROW_HEIGHT)
    frame.hasActiveObjectives = count > 0
    ns.ObjectiveTimers_ApplyVisibility()
  end

  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("PVP_MATCH_STATE_CHANGED")
  frame:RegisterEvent(P.ObjectiveUpdateEvent)
  frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then enteredWorld = true end
    if not enteredWorld then return end
    Refresh()
    if not ticker and currentBattleground then
      ticker = C_Timer.NewTicker(1, Refresh)
    end
  end)
end
