local addonName, ns = ...

local P = ns.Platform
local C_Timer, GetTime = C_Timer, GetTime
local MIN_WIDTH, PERIOD = 154, 30
local SYNC_INTERVAL = 5

local frame, defaultAnchor, refresh, moving

local function ApplyPosition()
  local point = NukeBoxDB.graveyardTimer.point
  frame:ClearAllPoints()
  if point then
    frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    frame:SetPoint("TOP", defaultAnchor, "BOTTOM", 0, -4)
  end
end

local function StopMoving()
  if not moving then return end
  moving = false
  frame:StopMovingOrSizing()
  frame:SetUserPlaced(false)
  local point, _, relativePoint, x, y = frame:GetPoint(1)
  NukeBoxDB.graveyardTimer.point = { point, relativePoint, x, y }
end

function ns.Graveyard_ApplySettings()
  if not frame then return end
  StopMoving()
  ApplyPosition()
  refresh()
  ns.Controls_Refresh()
end

function ns.Graveyard_Init(anchor)
  defaultAnchor = anchor
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetSize(MIN_WIDTH, 24)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  ApplyPosition()
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function()
    local config = NukeBoxDB.graveyardTimer
    if config.enabled and not config.locked then
      moving = true
      frame:StartMoving()
    end
  end)
  frame:SetScript("OnDragStop", StopMoving)
  frame:SetScript("OnHide", StopMoving)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetJustifyH("LEFT")
  frame:Hide()

  local timers, graveyards = {}, {}
  local ticker, lastSent
  local outOfRange = false
  local displayed

  local function Render(text)
    local config = NukeBoxDB.graveyardTimer
    local unlocked = config.enabled and not config.locked
    frame:EnableMouse(unlocked)
    if not config.enabled or (text == "" and not unlocked) then
      frame:Hide()
      return
    end
    if text == "" then text = "墓地复活倒计时 · 拖动定位" end
    if text ~= displayed then
      displayed = text
      label:SetText(text)
      frame:SetSize(math.max(MIN_WIDTH, math.ceil(label:GetStringWidth()) + 20),
        math.max(24, math.ceil(label:GetStringHeight()) + 10))
    end
    frame:Show()
  end

  local function Active()
    return P.IsInBattleground() and not P.IsMatchComplete()
  end

  local function Reset()
    if ticker then ticker:Cancel() end
    ticker, lastSent, displayed = nil, nil, nil
    timers, graveyards = {}, {}
    outOfRange = false
    Render("")
  end

  local function DiscoverGraveyards()
    local discovered = P.ReadGraveyards()
    for id, entry in pairs(graveyards) do
      if type(id) == "string" and not discovered[id] then
        local match = P.MatchGraveyard(discovered, entry)
        if match then
          local timer, previous = timers[id], timers[match.id]
          if timer and (not previous or timer.sampledAt > previous.sampledAt) then
            timers[match.id] = timer
          end
          timers[id], graveyards[id] = nil, nil
        end
      end
    end
    for id, entry in pairs(discovered) do graveyards[id] = entry end
  end

  local function Update()
    if not Active() then
      Reset()
      return
    end

    DiscoverGraveyards()
    local now = GetTime()
    local seconds, currentID
    if not outOfRange and P.CanShowGraveyardTimer() then
      seconds = P.GraveyardSeconds()
      if seconds and seconds <= PERIOD then
        local entry = P.NearbyGraveyard(graveyards)
        if entry then
          currentID = entry.id
          graveyards[0], timers[0] = nil, nil
          graveyards[currentID] = entry
        else
          currentID = 0
          graveyards[0] = { id = 0, name = "墓地复活（未知）" }
        end
        timers[currentID] = { deadline = now + seconds, sampledAt = now }
        if type(currentID) == "number" and currentID > 0 and P.Supports.GraveyardSync
          and (not lastSent or now - lastSent >= SYNC_INTERVAL) then
          local elapsed = P.GraveyardMatchElapsed()
          if elapsed then
            lastSent = now
            P.SendGraveyardSample(currentID, elapsed, seconds)
          end
        end
      else
        seconds = nil
      end
    end

    local rows = {}
    for id, graveyard in pairs(graveyards) do
      local timer = timers[id]
      local text
      if id == currentID then
        text = string.format("%s · %d 秒", graveyard.name, math.ceil(seconds))
      elseif timer then
        local remaining = (timer.deadline - now) % PERIOD
        if remaining == 0 then remaining = PERIOD end
        text = string.format("|cffaaaaaa%s · 约 %d 秒|r", graveyard.name, math.ceil(remaining))
      else
        text = string.format("|cffaaaaaa%s · 未知|r", graveyard.name)
      end
      rows[#rows + 1] = { name = graveyard.name, id = id, text = text }
    end
    table.sort(rows, function(a, b)
      if a.name == b.name then return tostring(a.id) < tostring(b.id) end
      return a.name < b.name
    end)

    local lines = {}
    for _, row in ipairs(rows) do lines[#lines + 1] = row.text end
    Render(table.concat(lines, "\n"))
  end

  refresh = Update

  local function Receive(id, elapsed, seconds)
    if not Active() or id <= 0 or seconds <= 0 or seconds > PERIOD then return end
    local now, matchElapsed = GetTime(), P.GraveyardMatchElapsed()
    if not matchElapsed then return end
    local age = matchElapsed - elapsed
    if age < -1 or age > SYNC_INTERVAL then return end
    local sampledAt = now - math.max(0, age)
    DiscoverGraveyards()
    if not graveyards[id] then return end
    local previous = timers[id]
    if previous and previous.sampledAt >= sampledAt then return end
    timers[id] = { deadline = sampledAt + seconds, sampledAt = sampledAt }
    Update()
  end

  if P.Supports.GraveyardSync then P.ObserveGraveyardSync(Receive) end

  local range = P.GraveyardRangeEvents
  frame:RegisterEvent(range.enter)
  frame:RegisterEvent(range.leave)
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("PLAYER_DEAD")
  frame:RegisterEvent("PLAYER_ALIVE")
  frame:RegisterEvent("PLAYER_UNGHOST")
  frame:RegisterEvent("PVP_MATCH_STATE_CHANGED")
  frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then Reset() end
    if not Active() then
      Reset()
      return
    end
    if event == range.leave then
      outOfRange = true
    elseif event == range.enter or event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" then
      outOfRange = false
    end
    if not ticker then ticker = C_Timer.NewTicker(0.25, Update) end
    Update()
  end)
  Update()
end
