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

local function Input(page, label, hint, getDB, key, apply, formatValue, parseValue, confirm)
  Label(page, "GameFontHighlight", label, 20, page.y - 5)
  local input = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  input:SetSize(90, 24)
  input:SetPoint("TOPLEFT", 194, page.y)
  input:SetAutoFocus(false)
  input:SetMaxLetters(18)
  local confirmButton
  if confirm then
    confirmButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    confirmButton:SetSize(58, 24)
    confirmButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
    confirmButton:SetText("确定")
    confirmButton:SetEnabled(false)
  end
  Label(page, "GameFontDisable", hint, confirm and 360 or 296, page.y - 5)
  local editing = false
  local function Refresh()
    if not editing then input:SetText(formatValue(getDB()[key])) end
    if confirmButton then confirmButton:SetEnabled(editing) end
  end

  local function Save(fromEnter)
    if not editing then return end
    local value = parseValue(input:GetText())
    if value == nil then
      ns.Print(label .. "，请输入 " .. hint)
      if fromEnter then
        if confirmButton then input:SetFocus() end
        input:HighlightText()
        return
      end
    end
    editing = false
    local db = getDB()
    local changed = value ~= nil and formatValue(value) ~= formatValue(db[key])
    if changed then db[key] = value end
    if fromEnter then input:ClearFocus() end
    Refresh()
    if changed and apply then apply() end
    if changed and confirmButton then ns.Print(label .. "已保存：" .. formatValue(value)) end
  end

  page.refresh[#page.refresh + 1] = Refresh
  input:SetScript("OnEditFocusGained", function(self)
    editing = true
    if confirmButton then confirmButton:SetEnabled(true) end
    self:HighlightText()
  end)
  input:SetScript("OnEditFocusLost", function()
    if not confirm then Save(false) end
  end)
  if confirmButton then
    input:SetScript("OnTextChanged", function(_, userInput)
      if userInput then editing = true; confirmButton:SetEnabled(true) end
    end)
    confirmButton:SetScript("OnClick", function() Save(true) end)
  end
  input:SetScript("OnEscapePressed", function(self)
    editing = false
    self:ClearFocus()
    Refresh()
  end)
  input:SetScript("OnEnterPressed", function() Save(true) end)
  page.y = page.y - 33
end

local function Number(page, label, getDB, key, apply, min, max, integer, confirm)
  Input(page, label, min .. "–" .. max .. (integer and "（整数）" or ""), getDB, key, apply,
    tostring, function(text)
      local n = tonumber(text)
      if n and n >= min and n <= max and (not integer or n % 1 == 0) then return n end
    end, confirm)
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
  local page = Page("NukeBox · 关键技能", "队列随原生冷却设置更新。数值输入后点击确定或按回车保存。")
  Check(page, "显示个人冷却队列", ns.KeyCooldowns_GetConfig, "enabled", ns.KeyCooldowns_Refresh)
  Check(page, "锁定冷却组位置（解锁后整体拖动）", ns.KeyCooldowns_GetConfig, "locked", ns.KeyCooldowns_Refresh)
  Check(page, "锁定冷却就绪提示位置（解锁后拖动提示框）", ns.KeyCooldowns_GetConfig, "centerLocked", ns.KeyCooldowns_ApplyCenterSettings)
  Number(page, "冷却就绪提示时长（秒）", ns.KeyCooldowns_GetConfig, "centerDuration", ns.KeyCooldowns_ApplyCenterSettings, 0.5, 10, false, true)
  if ns.Platform.Supports.CooldownVoice then
    Check(page, "冷却就绪语音", ns.KeyCooldowns_GetConfig, "voice")
    Number(page, "语音速度（0 为正常）", ns.KeyCooldowns_GetConfig, "voiceRate", ns.Options_Refresh, -10, 10, true, true)
    if ns.Platform.Supports.CooldownDialogSound then
      local dialog = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
      dialog:SetPoint("TOPLEFT", 16, page.y)
      Label(dialog, "GameFontHighlight", "对话音效（游戏声音设置，语音播报需要）", 36, -9)
      local function RefreshDialog()
        dialog:SetChecked(ns.Platform.IsCooldownDialogSoundEnabled())
      end
      dialog:SetScript("OnClick", function(self)
        ns.Platform.SetCooldownDialogSound(not not self:GetChecked())
        RefreshDialog()
      end)
      page.refresh[#page.refresh + 1] = RefreshDialog
      page:RegisterEvent("CVAR_UPDATE")
      page:SetScript("OnEvent", function()
        if page:IsShown() then RefreshDialog() end
      end)
      page.y = page.y - 32
    end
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

  local page = Page("NukeBox · 战场面板", "输入后按回车或离开焦点保存。战斗中的布局变更会在脱战后生效。")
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

  page = Page("NukeBox · 职业标记", "输入后按回车或离开焦点保存。自动开启的姓名板会在离开战场时恢复。")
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
