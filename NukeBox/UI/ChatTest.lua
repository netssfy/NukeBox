local addonName, ns = ...

local P = ns.Platform
local CHANNELS = {
  { key = "party", label = "小队 /p" },
  { key = "raid", label = "团队 /raid" },
  { key = "instance", label = "副本 /i" },
}
local COLOR = {
  ready = { 0.65, 0.68, 0.72 },
  waiting = { 1, 0.8, 0.36 },
  echo = { 0.4, 0.95, 0.55 },
  error = { 1, 0.4, 0.35 },
}
local format = string.format
local sequence = 0
local session = math.floor(GetTime() * 1000)

local function Text(parent, template, x, y)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  return text
end

function ns.ChatTest_Create(page)
  local context = Text(page, "GameFontHighlightSmall", 20, -76)
  context:SetWidth(455)
  context:SetJustifyH("LEFT")
  context:SetWordWrap(true)

  local function RefreshContext()
    context:SetText(P.GetChatTestContext())
  end
  page.refresh[#page.refresh + 1] = RefreshContext
  local methods = P.GetChatTestMethods()
  local startY, rowHeight = -145, 56
  local attempts, recent = {}, {}
  local calling
  local log = Text(page, "GameFontHighlightSmall", 20, startY - #methods * rowHeight - 46)
  log:SetWidth(465)
  log:SetJustifyH("LEFT")
  log:SetWordWrap(true)
  local title = Text(page, "GameFontNormal", 20, startY - #methods * rowHeight - 22)
  title:SetText("最近测试记录")

  local function DrawLog()
    local lines = {}
    for _, message in ipairs(recent) do lines[#lines + 1] = message end
    log:SetText(table.concat(lines, "\n"))
  end

  local function Log(message)
    table.insert(recent, 1, message)
    if #recent > 8 then table.remove(recent) end
    DrawLog()
  end

  local function SetResult(record, state, short, detail)
    record.state = state
    if record.cell.record == record then
      record.cell.status:SetText(short)
      record.cell.status:SetTextColor(unpack(COLOR[state] or COLOR.waiting))
    end
    Log(format("%s · %s · %s：%s", record.id, record.method, record.channel.label, detail or short))
  end

  local function Run(record)
    calling = record
    local status, detail = P.SendChatTest(record.methodKey, record.channel.key, record.message)
    calling = nil
    if record.state == "echo" or record.state == "error" then return end
    if status == "submitted" then
      SetResult(record, "waiting", "等待回显", detail)
    elseif status == "draft" then
      SetResult(record, "waiting", "等待回车", detail)
    else
      SetResult(record, "error", status == "redirected" and "频道转换" or "未发送", detail)
      return
    end
    C_Timer.After(5, function()
      if record.state == "waiting" then
        SetResult(record, "waiting", "未确认回显", "5 秒内未收到可读回显")
      end
    end)
  end

  local function Start(method, channel, cell)
    sequence = sequence + 1
    local id = format("%d-%d", session, sequence)
    local record = {
      id = id, method = method.label, methodKey = method.key, channel = channel, cell = cell,
      message = "NukeBox-ChatTest " .. id .. " " .. method.key .. "/" .. channel.key,
    }
    attempts[record.message] = record
    cell.record = record
    RefreshContext()
    SetResult(record, "waiting", "正在测试", P.GetChatTestContext():gsub("\n", " · "))
    if method.key == "deferred" then
      C_Timer.After(0.2, function() Run(record) end)
    else
      Run(record)
    end
  end

  for i, channel in ipairs(CHANNELS) do
    local heading = Text(page, "GameFontNormal", 170 + (i - 1) * 100, -120)
    heading:SetText(channel.label)
  end

  for row, method in ipairs(methods) do
    local y = startY - (row - 1) * rowHeight
    local label = Text(page, "GameFontHighlightSmall", 20, y - 8)
    label:SetWidth(140)
    label:SetJustifyH("LEFT")
    label:SetText(method.label)

    for col, channel in ipairs(CHANNELS) do
      local x = 170 + (col - 1) * 100
      local cell = {}
      local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
      button:SetSize(88, 24)
      button:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
      button:SetText("测试")
      button:SetEnabled(not not method.available)
      cell.status = Text(page, "GameFontHighlightSmall", x, y - 27)
      cell.status:SetText(method.available and "未测试" or "不可用")
      cell.status:SetTextColor(unpack(COLOR.ready))
      button:SetScript("OnClick", function() Start(method, channel, cell) end)
    end
  end

  local refreshButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  refreshButton:SetSize(90, 24)
  refreshButton:SetPoint("TOPRIGHT", page, "TOPLEFT", 452, -76)
  refreshButton:SetText("刷新状态")
  refreshButton:SetScript("OnClick", RefreshContext)

  P.ObserveChatTest(function(kind, first, second)
    if kind == "echo" then
      local record = attempts[first]
      if record then SetResult(record, "echo", "收到回显", "实际频道 " .. second) end
      return
    end
    if calling and calling.state ~= "echo" then
      SetResult(calling, "error", "客户端阻止", first .. " " .. tostring(second or ""))
    else
      Log("本插件收到客户端阻止事件：" .. first .. " " .. tostring(second or ""))
    end
  end)

  page:SetHeight(760)
  RefreshContext()
end
