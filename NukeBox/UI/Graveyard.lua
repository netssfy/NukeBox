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
  frame:Hide()

  local announce = ns.BGAnnounce_Create(frame)
  local timers, graveyards = {}, {}
  local ticker, lastSent, releasePoint, manualID
  local outOfRange = false
  local displayRows = {}
  local rowHeight = 19

  local function Calibrate(id)
    if not P.IsInBattleground() or P.IsMatchComplete() or id == 0 or not graveyards[id] or not timers[0] then return end
    timers[id] = timers[0]
    timers[0], graveyards[0] = nil, nil
    if P.CanShowGraveyardTimer() and not outOfRange then manualID = id end
    refresh()
  end

  local function CreateRow(index)
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(rowHeight)
    row:SetPoint("TOPLEFT", 8, -5 - (index - 1) * rowHeight)
    row:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(0.10, 0.64, 0.30, 0.30)
    row.highlight:Hide()
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.label:SetPoint("LEFT")
    row.label:SetJustifyH("LEFT")
    row.button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.button:SetSize(55, rowHeight)
    row.button:SetPoint("RIGHT")
    row.button:SetText("发送")
    row.button:Disable()
    row.calibrate = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.calibrate:SetSize(55, rowHeight)
    row.calibrate:SetPoint("RIGHT", row.button, "LEFT", -4, 0)
    row.calibrate:SetText("校准")
    row.calibrate:SetScript("OnClick", function() Calibrate(row.graveyardID) end)
    row.shortcut = CreateFrame("Frame", nil, row)
    row.shortcut:SetPoint("TOPLEFT")
    row.shortcut:SetPoint("BOTTOMRIGHT", row.button, "BOTTOMLEFT", -1, 0)
    return row
  end

  local function Render(rows)
    local config = NukeBoxDB.graveyardTimer
    local unlocked = config.enabled and not config.locked
    frame:EnableMouse(unlocked)
    if not config.enabled or (#rows == 0 and not unlocked) then
      frame:Hide()
      return
    end
    local placeholder = #rows == 0
    if placeholder then rows = { { text = "墓地复活倒计时 · 拖动定位" } } end
    local width = MIN_WIDTH
    for index, data in ipairs(rows) do
      local row = displayRows[index] or CreateRow(index)
      displayRows[index] = row
      row.label:SetText(data.text)
      row.highlight:SetShown(not not data.highlight)
      row.button:SetShown(not placeholder)
      row.graveyardID = data.id
      row.calibrate:SetShown(not not data.canCalibrate)
      row.shortcut:ClearAllPoints()
      row.shortcut:SetPoint("TOPLEFT")
      row.shortcut:SetPoint("BOTTOMRIGHT", data.canCalibrate and row.calibrate or row.button, "BOTTOMLEFT", -1, 0)
      local message = data.message
      announce:Set(row.button, message)
      announce:Set(row.shortcut, not unlocked and message or nil, true)
      local padding = placeholder and 20 or (data.canCalibrate and 140 or 80)
      width = math.max(width, math.ceil(row.label:GetStringWidth()) + padding)
      row:Show()
    end
    for index = #rows + 1, #displayRows do displayRows[index]:Hide() end
    frame:SetSize(width, math.max(24, #rows * rowHeight + 10))
    frame:Show()
    announce.Refresh()
  end

  local function Active()
    return P.IsInBattleground() and not P.IsMatchComplete()
  end

  local function Reset()
    if ticker then ticker:Cancel() end
    ticker, lastSent, releasePoint, manualID = nil, nil, nil, nil
    timers, graveyards = {}, {}
    outOfRange = false
    Render({})
  end

  local function DiscoverGraveyards()
    local discovered = P.ReadGraveyards()
    for id, entry in pairs(discovered) do
      if entry.catalog and P.MatchGraveyard(graveyards, entry) then discovered[id] = nil end
    end
    for id, entry in pairs(graveyards) do
      if type(id) == "string" and not discovered[id] then
        local match = P.MatchGraveyard(discovered, entry)
        if match then
          local timer, previous = timers[id], timers[match.id]
          if timer and (not previous or timer.sampledAt > previous.sampledAt) then
            timers[match.id] = timer
          end
          if manualID == id then manualID = match.id end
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
    local predicted = P.GraveyardReleasePosition()
    if predicted then releasePoint = predicted end
    local now = GetTime()
    local seconds, currentID, inferred
    if not outOfRange and P.CanShowGraveyardTimer() then
      seconds = P.GraveyardSeconds()
      if seconds and seconds <= PERIOD then
        local entry
        if manualID then
          entry, inferred = graveyards[manualID], true
        else
          local source
          entry, source, inferred = P.NearbyGraveyard(graveyards, releasePoint)
        end
        if entry then
          currentID = entry.id
          graveyards[0], timers[0] = nil, nil
          graveyards[currentID] = entry
        else
          currentID = 0
          graveyards[0] = { id = 0, name = "墓地复活（未知）" }
        end
        timers[currentID] = { deadline = now + seconds, sampledAt = now }
        if not inferred and type(currentID) == "number" and currentID > 0 and P.Supports.GraveyardSync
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

    local highlightedID, highlightLabel
    if currentID and currentID ~= 0 then
      highlightedID, highlightLabel = currentID, "当前"
    elseif not P.CanShowGraveyardTimer() or not outOfRange then
      local prediction = P.PredictGraveyard(graveyards, releasePoint)
      if prediction then highlightedID, highlightLabel = prediction.id, "预计" end
    end

    local rows = {}
    for id, graveyard in pairs(graveyards) do
      local timer = timers[id]
      local text, message
      if id == currentID and not inferred then
        text = string.format("%s · %d 秒", graveyard.name, math.ceil(seconds))
        message = string.format("%s 复活 %d 秒", graveyard.name, math.ceil(seconds))
      elseif timer then
        local remaining = (timer.deadline - now) % PERIOD
        if remaining == 0 then remaining = PERIOD end
        text = string.format("|cffaaaaaa%s · 约 %d 秒|r", graveyard.name, math.ceil(remaining))
        message = string.format("%s 复活约 %d 秒", graveyard.name, math.ceil(remaining))
      else
        text = string.format("|cffaaaaaa%s · 未知|r", graveyard.name)
      end
      local highlight = id == highlightedID
      if highlight then text = "|cff58ef89▶ " .. highlightLabel .. "|r " .. text end
      rows[#rows + 1] = {
        name = graveyard.name, id = id, text = text, message = message, highlight = highlight,
        canCalibrate = id ~= 0 and timers[0] ~= nil,
      }
    end
    table.sort(rows, function(a, b)
      if a.name == b.name then return tostring(a.id) < tostring(b.id) end
      return a.name < b.name
    end)

    Render(rows)
  end

  refresh = Update

  function ns.Graveyard_Diagnostics()
    if not Active() then
      ns.Print("请在战场中使用 /nb graveyard")
      return
    end
    local list, mapID, count = P.ReadGraveyards()
    local function Position(point)
      return point and point.x and string.format("%.2f, %.2f", point.x * 100, point.y * 100) or "不可读"
    end
    ns.Print(string.format("地图 ID：%s，API 墓地数量：%s", tostring(mapID or "未知"), tostring(count or "不可读")))
    for id, entry in pairs(list) do
      ns.Print(string.format("墓地 %s · %s · %s", tostring(id), entry.name, Position(entry)))
    end
    ns.Print("玩家坐标：" .. Position(P.GraveyardPlayerPosition()))
    local zones = P.GraveyardZones()
    ns.Print("区域名称：" .. (#zones > 0 and table.concat(zones, " / ") or "不可读"))
    ns.Print("系统预选墓地：" .. Position(P.GraveyardReleasePosition()) .. "；本次死亡缓存：" .. Position(releasePoint))
    ns.Print("系统剩余时间：" .. tostring(P.GraveyardSeconds() or "不可读"))
    local entry, reason = P.NearbyGraveyard(graveyards, releasePoint)
    if manualID and graveyards[manualID] then entry, reason = graveyards[manualID], "手动校准" end
    ns.Print("匹配结果：" .. (entry and entry.name or "未知") .. " · " .. reason)
  end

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
      releasePoint, manualID = nil, nil
    elseif event == range.enter or event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" then
      outOfRange = false
      if event == "PLAYER_DEAD" then
        releasePoint, manualID = nil, nil
        timers[0], graveyards[0] = nil, nil
      end
    elseif event == "PLAYER_UNGHOST" then
      releasePoint, manualID = nil, nil
    end
    if not ticker then ticker = C_Timer.NewTicker(0.25, Update) end
    Update()
  end)
  Update()
end
