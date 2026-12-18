local addonName, ns = ...

local P = ns.Platform
local WIDTH, HEIGHT, GAP = 220, 38, 4
local INVITE_DURATION = 120
local frame, refresh, moving

local function CreateRow(parent, index)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(WIDTH, HEIGHT)
  row:SetPoint("TOP", parent, "TOP", 0, -(index - 1) * (HEIGHT + GAP))

  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.90)
  ns.AddBorder(row, 1, 0.38, 0.32, 0.19)

  local name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  name:SetPoint("TOPLEFT", 8, -5)
  name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -70, -5)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name = name

  local time = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  time:SetPoint("TOPRIGHT", -8, -4)
  row.time = time

  local bar = CreateFrame("StatusBar", nil, row)
  bar:SetPoint("BOTTOMLEFT", 5, 5)
  bar:SetPoint("BOTTOMRIGHT", -5, 5)
  bar:SetHeight(5)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0.20, 0.20, 0.20, 1)
  row.bar = bar
  row:Hide()
  return row
end

local function UpdateRow(row, invite)
  local seconds = math.ceil(invite.seconds)
  row.name:SetText(invite.name or "战场入场邀请")
  row.time:SetFormattedText("%d:%02d", math.floor(seconds / 60), seconds % 60)
  local r, g, b = 0.89, 0.75, 0.34
  if seconds <= 10 then
    r, g, b = 1, 0.25, 0.22
  elseif seconds <= 30 then
    r, g, b = 1, 0.60, 0.20
  end
  row.time:SetTextColor(r, g, b)
  row.bar:SetMinMaxValues(0, INVITE_DURATION)
  row.bar:SetValue(invite.seconds)
  row.bar:SetStatusBarColor(r, g, b)
  row:Show()
end

local function ApplyPosition()
  local point = NukeBoxDB.queueTimer.point
  frame:ClearAllPoints()
  if point then
    frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    frame:SetPoint("TOP", UIParent, "TOP", 0, -112)
  end
end

local function StopMoving()
  if not moving then return end
  moving = false
  frame:StopMovingOrSizing()
  frame:SetUserPlaced(false)
  local point, _, relativePoint, x, y = frame:GetPoint(1)
  NukeBoxDB.queueTimer.point = { point, relativePoint, x, y }
end

function ns.QueueTimer_ApplySettings()
  if not frame then return end
  StopMoving()
  ApplyPosition()
  refresh()
end

function ns.QueueTimer_Init()
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  ApplyPosition()
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function()
    if NukeBoxDB.queueTimer.enabled and not NukeBoxDB.queueTimer.locked then
      moving = true
      frame:StartMoving()
    end
  end)
  frame:SetScript("OnDragStop", StopMoving)
  frame:SetScript("OnHide", StopMoving)
  frame:Hide()

  local placeholder = CreateFrame("Frame", nil, frame)
  placeholder:SetAllPoints()
  local bg = placeholder:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.90)
  ns.AddBorder(placeholder, 1, 0.38, 0.32, 0.19)
  local label = placeholder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetText("战场排队倒计时 · 拖动定位")
  placeholder:Hide()

  local rows, ticker = {}, nil
  local active = {}
  local saved = NukeBoxDB.queueTimer.invites or {}

  local function ReadInvites()
    local snapshot = P.ReadQueueInvites()
    if not snapshot then return end

    local now, serverNow = GetTime(), GetServerTime()
    local nextActive, nextSaved = {}, {}
    for _, invite in ipairs(snapshot) do
      local entry = active[invite.slot]
      if not entry or (invite.name and entry.name and invite.name ~= entry.name) then
        local previous = saved[invite.slot]
        local expires = serverNow + INVITE_DURATION
        local deadline = now + INVITE_DURATION
        if previous and previous.name == invite.name then
          expires = previous.expires
          deadline = now + math.min(INVITE_DURATION, expires - serverNow)
        end
        entry = { slot = invite.slot, name = invite.name, deadline = deadline, expires = expires }
      end
      entry.name = invite.name or entry.name
      nextActive[invite.slot] = entry
      nextSaved[invite.slot] = { name = entry.name, expires = entry.expires }
    end
    active, saved = nextActive, nextSaved
    NukeBoxDB.queueTimer.invites = saved
  end

  refresh = function()
    local config = NukeBoxDB.queueTimer
    local invites = {}
    if config.enabled then
      local now = GetTime()
      for _, entry in pairs(active) do
        local seconds = entry.deadline - now
        if seconds > 0 then
          invites[#invites + 1] = { slot = entry.slot, name = entry.name, seconds = seconds }
        end
      end
    end
    table.sort(invites, function(a, b)
      if a.seconds ~= b.seconds then return a.seconds < b.seconds end
      return a.slot < b.slot
    end)
    for i, invite in ipairs(invites) do
      local row = rows[i] or CreateRow(frame, i)
      rows[i] = row
      UpdateRow(row, invite)
    end
    for i = #invites + 1, #rows do rows[i]:Hide() end
    local unlocked = config.enabled and not config.locked
    placeholder:SetShown(unlocked and #invites == 0)
    frame:EnableMouse(unlocked)
    frame:SetHeight(math.max(HEIGHT, #invites * (HEIGHT + GAP) - GAP))
    frame:SetShown(#invites > 0 or unlocked)

    if #invites > 0 and not ticker then
      ticker = C_Timer.NewTicker(0.2, refresh)
    elseif #invites == 0 and ticker then
      ticker:Cancel()
      ticker = nil
    end
  end

  frame:RegisterEvent(P.QueueInviteEvent)
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:SetScript("OnEvent", function()
    ReadInvites()
    refresh()
  end)
  ReadInvites()
  refresh()
end