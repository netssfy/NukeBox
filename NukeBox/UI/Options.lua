local addonName, ns = ...

local Settings = Settings
local category
local pages = {}
local cooldownPage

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

function ns.Options_RefreshKeyCooldowns()
  if cooldownPage and cooldownPage:IsVisible() then
    for _, refresh in ipairs(cooldownPage.refresh) do refresh() end
  end
end

local function CreateKeyCooldownsPage()
  local page = Page("NukeBox · 关键技能", "为当前角色添加已学会的技能。屏幕下方会显示冷却。")
  local enabled = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  enabled:SetPoint("TOPLEFT", 16, -76)
  Label(enabled, "GameFontHighlight", "显示关键技能冷却", 36, -9)
  enabled:SetScript("OnClick", function(self)
    local config = ns.KeyCooldowns_GetConfig()
    if not config then return end
    config.enabled = not not self:GetChecked()
    ns.KeyCooldowns_Refresh()
  end)
  Label(page, "GameFontHighlight", "技能名或 ID", 20, -119)
  local input = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  input:SetSize(170, 24)
  input:SetPoint("TOPLEFT", 117, -113)
  input:SetAutoFocus(false)
  input:SetMaxLetters(100)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local add = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  add:SetSize(68, 24)
  add:SetPoint("LEFT", input, "RIGHT", 8, 0)
  add:SetText("添加")
  local feedback = Label(page, "GameFontHighlightSmall", "", 20, -145)
  local function AddSpell()
    local message = ns.KeyCooldowns_Add(input:GetText())
    feedback:SetText(message or "")
    if message then return end
    input:SetText("")
    input:ClearFocus()
    ns.Options_RefreshKeyCooldowns()
  end
  add:SetScript("OnClick", AddSpell)
  input:SetScript("OnEnterPressed", AddSpell)

  Label(page, "GameFontHighlight", "结束动效", 20, -178)
  local function SelectedStyle()
    local config = ns.KeyCooldowns_GetConfig()
    return config and config.finishStyle or "none"
  end
  local function SelectStyle(style)
    local config = ns.KeyCooldowns_GetConfig()
    if config then config.finishStyle = style end
  end
  local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
  dropdown:SetSize(146, 25)
  dropdown:SetPoint("TOPLEFT", 113, -171)
  dropdown:SetDefaultText(ns.KeyCooldowns_Styles[1].label)
  dropdown:SetupMenu(function(_, menu)
    for _, style in ipairs(ns.KeyCooldowns_Styles) do
      menu:CreateRadio(style.label, function(value) return SelectedStyle() == value end, SelectStyle, style.key)
    end
  end)
  local previewButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  previewButton:SetSize(68, 24)
  previewButton:SetPoint("LEFT", dropdown, "RIGHT", 8, 0)
  previewButton:SetText("预览")
  local preview = ns.KeyCooldowns_CreatePreview(page)
  preview:SetPoint("LEFT", previewButton, "RIGHT", 12, 0)
  previewButton:SetScript("OnClick", function()
    ns.KeyCooldowns_PlayPreview(preview, SelectedStyle())
  end)

  local rows = {}
  local countLabel = Label(page, "GameFontNormal", "", 20, -214)
  for index = 1, ns.KeyCooldowns_MaxSpells do
    local row = CreateFrame("Frame", nil, page)
    local secondColumn = index > 6
    local y = -237 - ((index - 1) % 6) * 27
    row:SetPoint("TOPLEFT", page, secondColumn and "TOP" or "TOPLEFT", secondColumn and 6 or 20, y)
    row:SetPoint("RIGHT", page, secondColumn and "RIGHT" or "CENTER", -12, 0)
    row:SetHeight(24)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT")
    local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    remove:SetSize(44, 22)
    remove:SetPoint("RIGHT")
    remove:SetText("移除")
    local name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    name:SetPoint("RIGHT", remove, "LEFT", -4, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    remove:SetScript("OnClick", function()
      local config = ns.KeyCooldowns_GetConfig()
      if not config or not config.spells[index] then return end
      table.remove(config.spells, index)
      feedback:SetText("")
      ns.KeyCooldowns_Refresh()
      ns.Options_RefreshKeyCooldowns()
    end)
    rows[index] = { frame = row, icon = icon, name = name }
  end

  page.refresh[1] = function()
    local config = ns.KeyCooldowns_GetConfig()
    local spells = config and config.spells
    enabled:SetChecked(config and config.enabled or false)
    enabled:SetEnabled(config ~= nil)
    add:SetEnabled(config ~= nil)
    dropdown:SetEnabled(config ~= nil)
    dropdown:GenerateMenu()
    countLabel:SetText(spells and string.format("已添加 %d / %d", #spells, #rows) or "角色数据尚未就绪")
    for index, row in ipairs(rows) do
      local id = spells and spells[index]
      if id then
        local name, texture, castID = ns.Platform.KeySpellInfo(id)
        row.name:SetText((name or tostring(id)) .. (castID and "" or "（未学会）"))
        row.icon:SetTexture(texture or 134400)
      end
      row.frame:SetShown(id ~= nil)
    end
  end
  Settings.RegisterCanvasLayoutSubcategory(category, page, "关键技能")
  return page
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
  if ns.Platform.Supports.KeyCooldowns then cooldownPage = CreateKeyCooldownsPage() end
end

function ns.Options_Open()
  Settings.OpenToCategory(category:GetID())
end
