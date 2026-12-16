local addonName, ns = ...

local P = ns.Platform
local ROW_HEIGHT = 18
local CHAT_MAX_BYTES = 240
local frame, defaultAnchor

local function ByDeadline(a, b)
  local first, second = a.deadline or math.huge, b.deadline or math.huge
  if first ~= second then return first < second end
  return a.name < b.name
end

local function FormatTime(entry, now)
  local seconds = math.ceil(entry.deadline - now)
  return string.format("%s%d:%02d", entry.estimated and "~" or "", math.floor(seconds / 60), seconds % 60)
end

local function RaidSummary(battleground, active)
  local now = GetTime()
  local parts = {}
  for _, entry in ipairs(active) do
    if entry.deadline and entry.deadline > now then
      parts[#parts + 1] = entry.name .. " " .. FormatTime(entry, now)
    end
  end
  local total = #parts
  for count = total, 1, -1 do
    local suffix = count < total and string.format("（另 %d 项）", total - count) or ""
    local message = "NukeBox " .. battleground.title .. " · " .. table.concat(parts, "，", 1, count) .. suffix
    if #message <= CHAT_MAX_BYTES then return message end
  end
end

local function CreateRow(parent, index)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -23 - (index - 1) * ROW_HEIGHT)
  row:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  local time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  time:SetPoint("RIGHT")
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
  frame:SetScript("OnHide", StopMoving)
  local heading = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  heading:SetPoint("TOPLEFT", 8, -5)
  frame:Hide()

  local ticker
  local currentBattleground
  local rows, state = {}, {}
  local active = {}

  if P.Supports.ObjectiveRaidChat then
    local announce = CreateFrame("Button", nil, handle, "UIPanelButtonTemplate")
    announce:SetSize(64, 20)
    announce:SetPoint("TOPRIGHT", -5, -2)
    announce:SetText("发团队")
    announce:SetScript("OnClick", function()
      if not currentBattleground or currentBattleground ~= P.GetObjectiveBattleground() then return end
      local message = RaidSummary(currentBattleground, active)
      if not message then
        ns.Print("当前没有可发送的争夺倒计时。")
        return
      end
      local result = P.SendObjectiveRaidChat(message)
      if result == "noRaid" then
        ns.Print("当前没有 RAID 团队频道。")
      elseif result == "draft" then
        ns.Print("已填入团队聊天，按回车发送。")
      elseif result == "blocked" then
        ns.Print("客户端限制了团队聊天发送。")
      end
    end)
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
      frame:Hide()
      return
    end

    local now = GetTime()
    local snapshot = P.ReadBattlegroundObjectives(battleground)
    if snapshot then
      local nextState = {}
      for name, objective in pairs(snapshot) do
        local previous = state[name]
        local entry = { name = name, contested = objective.contested, attacker = objective.attacker }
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
    table.sort(active, ByDeadline)
    for index, entry in ipairs(active) do
      local row = rows[index] or CreateRow(frame, index)
      rows[index] = row
      row.name:SetText(entry.name)
      if entry.deadline then
        row.time:SetText(FormatTime(entry, now))
      else
        row.time:SetText("—")
      end
      row:Show()
    end
    for index = #active + 1, #rows do rows[index]:Hide() end
    frame:SetHeight(28 + #active * ROW_HEIGHT)
    frame:SetShown(#active > 0)
  end

  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("PVP_MATCH_STATE_CHANGED")
  frame:RegisterEvent(P.ObjectiveUpdateEvent)
  frame:SetScript("OnEvent", function()
    Refresh()
    if not ticker and currentBattleground then
      ticker = C_Timer.NewTicker(1, Refresh)
    end
  end)
end
