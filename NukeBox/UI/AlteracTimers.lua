local addonName, ns = ...

local P = ns.Platform
local ROW_HEIGHT, ESTIMATED_DURATION = 18, 300

local function ByDeadline(a, b)
  local first, second = a.deadline or math.huge, b.deadline or math.huge
  if first ~= second then return first < second end
  return a.name < b.name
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

function ns.AlteracTimers_Init(anchor)
  local frame = CreateFrame("Frame", nil, anchor)
  frame:SetPoint("TOP", anchor, "BOTTOM", 0, -34)
  frame:SetWidth(248)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  heading:SetPoint("TOPLEFT", 8, -5)
  heading:SetText("奥山争夺倒计时")
  frame:Hide()

  local ticker
  local rows, state = {}, {}

  local function Refresh()
    if not P.IsAlteracMatchActive() then
      if ticker then ticker:Cancel() end
      ticker = nil
      wipe(state)
      frame:Hide()
      return
    end

    local now = GetTime()
    local snapshot = P.ReadAlteracObjectives()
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
            entry.deadline = now + ESTIMATED_DURATION
            entry.estimated = true
          else
            entry.deadline, entry.estimated = previous.deadline, previous.estimated
          end
        end
        nextState[name] = entry
      end
      state = nextState
    end

    local active = {}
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
        local seconds = math.ceil(entry.deadline - now)
        row.time:SetFormattedText("%s%d:%02d", entry.estimated and "~" or "", math.floor(seconds / 60), seconds % 60)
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
  frame:RegisterEvent(P.AlteracObjectiveEvent)
  frame:SetScript("OnEvent", function()
    Refresh()
    if not ticker and P.IsAlteracMatchActive() then
      ticker = C_Timer.NewTicker(1, Refresh)
    end
  end)
end
