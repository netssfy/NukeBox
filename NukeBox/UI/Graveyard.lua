local addonName, ns = ...

local P = ns.Platform
local C_Timer, GetTime = C_Timer, GetTime
local MIN_WIDTH, PERIOD = 154, 30
local SYNC_INTERVAL = 5

function ns.Graveyard_Init(anchor)
  local frame = CreateFrame("Frame", nil, anchor)
  frame:SetSize(MIN_WIDTH, 24)
  frame:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetJustifyH("LEFT")
  frame:Hide()

  local timers = {}
  local ticker, lastSent
  local outOfRange = false
  local displayed

  local function Active()
    return P.IsInBattleground() and not P.IsMatchComplete()
  end

  local function Reset()
    if ticker then ticker:Cancel() end
    ticker, lastSent, displayed = nil, nil, nil
    timers = {}
    outOfRange = false
    frame:Hide()
  end

  local function Update()
    if not Active() then
      Reset()
      return
    end

    local now = GetTime()
    local seconds, currentID
    if not outOfRange and P.CanShowGraveyardTimer() then
      seconds = P.GraveyardSeconds()
      if seconds and seconds <= PERIOD then
        local id, name = P.NearbyGraveyard()
        if id then
          currentID = id
          timers[0] = nil
          timers[id] = { name = name, deadline = now + seconds, sampledAt = now }
          if P.Supports.GraveyardSync and (not lastSent or now - lastSent >= SYNC_INTERVAL) then
            local elapsed = P.GraveyardMatchElapsed()
            if elapsed then
              lastSent = now
              P.SendGraveyardSample(id, elapsed, seconds)
            end
          end
        else
          currentID = 0
          timers[0] = { name = "墓地复活（未知）", deadline = now + seconds, sampledAt = now }
        end
      else
        seconds = nil
      end
    end

    local rows = {}
    for id, timer in pairs(timers) do
      local remaining = (timer.deadline - now) % PERIOD
      if remaining == 0 then remaining = PERIOD end
      local text = id == currentID
        and string.format("%s · %d 秒", timer.name, math.ceil(seconds))
        or string.format("|cffaaaaaa%s · 约 %d 秒|r", timer.name, math.ceil(remaining))
      rows[#rows + 1] = { name = timer.name, id = id, text = text }
    end
    table.sort(rows, function(a, b)
      if a.name == b.name then return a.id < b.id end
      return a.name < b.name
    end)

    local lines = {}
    for _, row in ipairs(rows) do lines[#lines + 1] = row.text end
    local text = table.concat(lines, "\n")
    if text == displayed then return end
    displayed = text
    if #lines == 0 then
      frame:Hide()
      return
    end
    label:SetText(text)
    frame:SetSize(math.max(MIN_WIDTH, math.ceil(label:GetStringWidth()) + 20),
      math.max(24, math.ceil(label:GetStringHeight()) + 10))
    frame:Show()
  end

  local function Receive(id, elapsed, seconds)
    if not Active() or id <= 0 or seconds <= 0 or seconds > PERIOD then return end
    local now, matchElapsed = GetTime(), P.GraveyardMatchElapsed()
    if not matchElapsed then return end
    local age = matchElapsed - elapsed
    if age < -1 or age > SYNC_INTERVAL then return end
    local sampledAt = now - math.max(0, age)
    local previous = timers[id]
    if previous and previous.sampledAt >= sampledAt then return end
    local name = P.GraveyardLabel(id)
    if not name then return end
    timers[id] = { name = name, deadline = sampledAt + seconds, sampledAt = sampledAt }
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
end
