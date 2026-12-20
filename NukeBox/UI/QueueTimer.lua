local addonName, ns = ...

local P = ns.Platform
local WIDTH, HEIGHT, GAP = P.Supports.QueueInviteActions and 330 or 220, 38, 4
local ACTION_WIDTH = P.Supports.QueueInviteActions and 110 or 0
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
  name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -70 - ACTION_WIDTH, -5)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name = name

  local time = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  time:SetPoint("TOPRIGHT", -8 - ACTION_WIDTH, -4)
  row.time = time

  local bar = CreateFrame("StatusBar", nil, row)
  bar:SetPoint("TOPLEFT", 5, -28)
  bar:SetPoint("TOPRIGHT", -5, -28)
  bar:SetHeight(5)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0.20, 0.20, 0.20, 1)
  row.bar = bar

  if P.Supports.QueueInviteActions then
    local enter = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    enter:SetSize(50, 22)
    enter:SetPoint("TOPRIGHT", -59, -2)
    enter:SetText("进入")
    enter:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("在游戏确认窗口点击进入战场")
      GameTooltip:Show()
    end)
    enter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    enter:SetScript("OnClick", function()
      P.OpenQueueInviteConfirmation(row.slot, row.inviteName)
      refresh()
    end)

    local leave = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    leave:SetSize(50, 22)
    leave:SetPoint("TOPRIGHT", -5, -2)
    leave:SetText("离开")
    leave:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("在游戏确认窗口点击离开队列")
      GameTooltip:Show()
    end)
    leave:SetScript("OnLeave", function() GameTooltip:Hide() end)
    leave:SetScript("OnClick", function()
      P.OpenQueueInviteConfirmation(row.slot, row.inviteName)
      refresh()
    end)
  end
  row:Hide()
  return row
end

local function UpdateRow(row, invite)
  row.slot, row.inviteName = invite.slot, invite.name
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
  row.bar:SetMinMaxValues(0, invite.maxSeconds)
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
  local maximums = {}
  NukeBoxDB.queueTimer.invites = nil
  refresh = function()
    local config = NukeBoxDB.queueTimer
    local invites, hasPending = {}, false
    if config.enabled then invites, hasPending = P.ReadQueueInvites() end
    local observed = {}
    for _, invite in ipairs(invites) do
      local previous = maximums[invite.slot]
      local maximum = previous and previous.name == invite.name and previous.seconds or 0
      invite.maxSeconds = math.max(maximum, invite.seconds)
      observed[invite.slot] = { name = invite.name, seconds = invite.maxSeconds }
    end
    maximums = observed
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

    if hasPending and not ticker then
      ticker = C_Timer.NewTicker(0.2, refresh)
    elseif not hasPending and ticker then
      ticker:Cancel()
      ticker = nil
    end
  end

  frame:RegisterEvent(P.QueueInviteEvent)
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:SetScript("OnEvent", refresh)
  refresh()
end
