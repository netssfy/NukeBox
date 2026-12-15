local addonName, ns = ...

local P = ns.Platform
local C_Timer = C_Timer
local MIN_WIDTH = 154

function ns.Graveyard_Init(anchor)
  local frame = CreateFrame("Frame", nil, anchor)
  frame:SetSize(MIN_WIDTH, 24)
  frame:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.05, 0.07, 0.85)
  local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  frame:Hide()

  local ticker
  local outOfRange = false
  local displayed, displayedName

  local function Stop()
    if ticker then ticker:Cancel() end
    ticker = nil
    displayed, displayedName = nil, nil
    frame:Hide()
  end

  local function Update()
    if outOfRange or not P.CanShowGraveyardTimer() then
      Stop()
      return
    end
    local seconds = P.GraveyardSeconds()
    local remaining = seconds and math.ceil(seconds)
    local name = remaining and P.GraveyardName()
    if remaining ~= displayed or name ~= displayedName then
      displayed, displayedName = remaining, name
      if remaining then
        label:SetFormattedText("%s · %d 秒", name or "墓地复活", remaining)
        frame:SetWidth(math.max(MIN_WIDTH, math.ceil(label:GetStringWidth()) + 20))
        frame:Show()
      else
        frame:Hide()
      end
    end
  end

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
    if event == range.leave or event == "PLAYER_UNGHOST" or event == "PLAYER_DEAD" then
      outOfRange = event == range.leave
      Stop()
      return
    end
    if event == range.enter or event == "PLAYER_ENTERING_WORLD" then
      outOfRange = false
    end
    if not outOfRange and P.CanShowGraveyardTimer() and not ticker then
      ticker = C_Timer.NewTicker(0.25, Update)
    end
    Update()
  end)
end
