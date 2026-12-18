local addonName, ns = ...

local Settings = Settings
local category
local pages = {}

local function Label(parent, template, text, x, y)
  local label = parent:CreateFontString(nil, "ARTWORK", template)
  label:SetPoint("TOPLEFT", x, y)
  label:SetText(text)
  return label
end

local function Page(title, description)
  local page = CreateFrame("Frame")
  page.refresh = {}
  page.y = -76
  page:Hide()
  Label(page, "GameFontNormalLarge", title, 20, -20)
  Label(page, "GameFontHighlight", description, 20, -48)
  page:SetScript("OnShow", ns.Options_Refresh)
  pages[#pages + 1] = page
  return page
end

local function Check(page, label, getDB, key, apply)
  local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  check:SetPoint("TOPLEFT", 16, page.y)
  Label(check, "GameFontHighlight", label, 36, -9)
  check:SetScript("OnClick", function(self)
    getDB()[key] = not not self:GetChecked()
    if apply then apply() end
  end)
  page.refresh[#page.refresh + 1] = function()
    check:SetChecked(getDB()[key])
  end
  page.y = page.y - 32
end

local function Input(page, label, hint, getDB, key, apply, formatValue, parseValue)
  Label(page, "GameFontHighlight", label, 20, page.y - 5)
  local input = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  input:SetSize(90, 24)
  input:SetPoint("TOPLEFT", 194, page.y)
  input:SetAutoFocus(false)
  input:SetMaxLetters(18)
  Label(page, "GameFontDisable", hint, 296, page.y - 5)
  local function Refresh()
    input:SetText(formatValue(getDB()[key]))
  end
  page.refresh[#page.refresh + 1] = Refresh
  input:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  input:SetScript("OnEditFocusLost", Refresh)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  input:SetScript("OnEnterPressed", function(self)
    local value = parseValue(self:GetText())
    if value == nil then
      ns.Print(label .. "，请输入 " .. hint)
      self:HighlightText()
      return
    end
    getDB()[key] = value
    self:ClearFocus()
    apply()
  end)
  page.y = page.y - 33
end

local function Number(page, label, getDB, key, apply, min, max, integer)
  Input(page, label, min .. "–" .. max .. (integer and "（整数）" or ""), getDB, key, apply,
    tostring, function(text)
      local n = tonumber(text)
      if n and n >= min and n <= max and (not integer or n % 1 == 0) then return n end
    end)
end

local function Color(page, label, key, getDB, apply)
  Input(page, label, "#RRGGBB", getDB, key, apply, function(rgb)
    return string.format("#%02X%02X%02X",
      math.floor(rgb[1] * 255 + 0.5), math.floor(rgb[2] * 255 + 0.5), math.floor(rgb[3] * 255 + 0.5))
  end, function(text)
    local r, g, b = text:match("^%s*#?(%x%x)(%x%x)(%x%x)%s*$")
    if r then return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 } end
  end)
end

function ns.Options_Refresh()
  for _, page in ipairs(pages) do
    if page:IsShown() then
      for _, refresh in ipairs(page.refresh) do refresh() end
    end
  end
end

local function CreateKeyCooldownsPage()
  local page = Page("NukeBox · 关键技能", "队列随游戏原生「冷却设置」的当前布局更新。")
  Check(page, "显示个人冷却队列", ns.KeyCooldowns_GetConfig, "enabled", ns.KeyCooldowns_Refresh)
  Check(page, "锁定队列位置（解锁后拖动队列框）", ns.KeyCooldowns_GetConfig, "locked", ns.KeyCooldowns_Refresh)
  Check(page, "锁定中央通知位置（解锁后拖动通知框）", ns.KeyCooldowns_GetConfig, "centerLocked", ns.KeyCooldowns_ApplyCenterSettings)
  Number(page, "中央通知时长（秒）", ns.KeyCooldowns_GetConfig, "centerDuration", ns.KeyCooldowns_ApplyCenterSettings, 0.5, 10)
  if ns.Platform.Supports.CooldownVoice then
    Check(page, "冷却就绪语音", ns.KeyCooldowns_GetConfig, "voice")
    local voiceTest = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    voiceTest:SetSize(92, 25)
    voiceTest:SetPoint("TOPLEFT", 20, page.y - 8)
    voiceTest:SetText("测试语音")
    voiceTest:SetScript("OnClick", ns.KeyCooldowns_TestVoice)
    page.y = page.y - 34
  end

  local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  button:SetSize(82, 25)
  button:SetPoint("TOPLEFT", 20, page.y - 8)
  button:SetText("预览")
  local preview = ns.KeyCooldowns_CreatePreview(page)
  preview:SetPoint("LEFT", button, "RIGHT", 14, 0)
  button:SetScript("OnClick", function() ns.KeyCooldowns_PlayPreview(preview) end)
  Settings.RegisterCanvasLayoutSubcategory(category, page, "关键技能")
end

local function CreateOtherPage()
  local page = Page("NukeBox · 其他", "在此设置战场排队入场提示。")
  local function QueueDB() return NukeBoxDB.queueTimer end
  Check(page, "显示战场排队倒计时", QueueDB, "enabled", ns.QueueTimer_ApplySettings)
  Check(page, "锁定排队倒计时位置（解锁后拖动）", QueueDB, "locked", ns.QueueTimer_ApplySettings)
  Settings.RegisterCanvasLayoutSubcategory(category, page, "其他")
end

local function AddBattlegroundPages()
  for _, battleground in ipairs(ns.Platform.Battlegrounds or {}) do
    local function DB() return NukeBoxDB.battlegrounds[battleground.key] end
    local page = Page("NukeBox · " .. battleground.label, "显示选项与对应的全局开关同时生效。")
    Check(page, "显示敌方面板", DB, "enemies", ns.Settings_ApplyPanels)
    Check(page, "显示队友面板", DB, "allies", ns.Settings_ApplyPanels)
    if battleground.duration and ns.Platform.Supports.ObjectiveTimers then
      Check(page, "显示资源争夺倒计时", DB, "objectives", ns.ObjectiveTimers_ApplyVisibility)
    end
    if DB().twoColumns ~= nil then
      Check(page, "名单显示两列", DB, "twoColumns", ns.Settings_ApplyPanels)
    end
    Settings.RegisterCanvasLayoutSubcategory(category, page, battleground.label)
  end
end

function ns.Options_Init()
  local function DB() return NukeBoxDB end
  local function Enemies() return NukeBoxDB.enemies end
  local function Allies() return NukeBoxDB.allies end
  local function Markers() return NukeBoxDB.markers end
  local panels, markers = ns.Settings_ApplyPanels, ns.Markers_Refresh

  local page = Page("NukeBox · 战场面板", "输入后按回车保存。战斗中的布局变更会在脱战后生效。")
  Check(page, "锁定面板位置", DB, "locked")
  Check(page, "显示敌方面板", Enemies, "enabled", panels)
  Check(page, "显示队友面板", Allies, "enabled", panels)
  Check(page, "显示敌方施法条", DB, "showCast", panels)
  Number(page, "敌方面板缩放", Enemies, "scale", panels, 0.5, 2)
  Number(page, "队友面板缩放", Allies, "scale", panels, 0.5, 2)
  Number(page, "敌方面板不透明度 (%)", Enemies, "opacity", panels, 0, 100, true)
  Number(page, "队友面板不透明度 (%)", Allies, "opacity", panels, 0, 100, true)
  Number(page, "紧凑模式起始人数", DB, "compactAt", panels, 1, 41, true)
  local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  reset:SetSize(160, 26)
  reset:SetPoint("TOPLEFT", 20, page.y - 12)
  reset:SetText("重置所有设置和位置")
  reset:SetScript("OnClick", ns.Settings_Reset)
  category = Settings.RegisterCanvasLayoutCategory(page, addonName)
  Settings.RegisterAddOnCategory(category)
  AddBattlegroundPages()

  page = Page("NukeBox · 职业标记", "输入后按回车保存。自动开启的姓名板会在离开战场时恢复。")
  Check(page, "启用职业标记", Markers, "enabled", ns.Settings_ApplyMarkers)
  Check(page, "显示敌方标记", Markers, "showEnemies", ns.Settings_ApplyMarkers)
  Check(page, "显示友方标记（需要客户端支持）", Markers, "showAllies", ns.Settings_ApplyMarkers)
  Check(page, "在战场中自动开启姓名板", Markers, "manageCVars", ns.Settings_ApplyMarkers)
  Number(page, "图标大小", Markers, "size", markers, 16, 64)
  Number(page, "垂直偏移", Markers, "offsetY", markers, -64, 128)
  Number(page, "不透明度", Markers, "alpha", markers, 0, 1)
  Number(page, "当前目标的图标缩放", Markers, "targetScale", markers, 1, 2)
  Color(page, "敌方边框颜色", "enemyColor", Markers, markers)
  Color(page, "友方边框颜色", "allyColor", Markers, markers)
  Settings.RegisterCanvasLayoutSubcategory(category, page, "职业标记")
  if ns.Platform.Supports.KeyCooldowns then CreateKeyCooldownsPage() end
  if ns.Platform.Supports.QueueInviteTimer then CreateOtherPage() end
end

function ns.Options_Open()
  Settings.OpenToCategory(category:GetID())
end
