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

local function PageIsShown(page)
  return (page.optionsRoot or page):IsShown()
end

local function Page(title, description, scrollable)
  local root = CreateFrame("Frame")
  root:Hide()
  local page = root
  if scrollable then
    local scroll = CreateFrame("ScrollFrame", nil, root, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", root, "TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -28, 0)
    page = CreateFrame("Frame", nil, scroll)
    page:SetSize(1, 1)
    page.optionsRoot, page.scroll = root, scroll
    scroll:SetScrollChild(page)
    scroll:HookScript("OnSizeChanged", function(self)
      page:SetWidth(math.max(1, self:GetWidth()))
      if PageIsShown(page) then ns.Options_Refresh() end
    end)
  end
  page.refresh = {}
  page.y = -76
  Label(page, "GameFontNormalLarge", title, 20, -20)
  Label(page, "GameFontHighlight", description, 20, -48)
  root:SetScript("OnShow", ns.Options_Refresh)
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

  local confirmButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  confirmButton:SetSize(58, 24)
  confirmButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  confirmButton:SetText("确定")
  confirmButton:SetEnabled(false)
  Label(page, "GameFontDisable", hint, 360, page.y - 5)

  local editing = false
  local function Refresh()
    if not editing then input:SetText(formatValue(getDB()[key])) end
    confirmButton:SetEnabled(editing)
  end

  local function Save()
    if not editing then return end
    local value = parseValue(input:GetText())
    if value == nil then
      ns.Print(label .. "，请输入 " .. hint)
      input:SetFocus()
      input:HighlightText()
      return
    end

    editing = false
    local db = getDB()
    local changed = formatValue(value) ~= formatValue(db[key])
    if changed then db[key] = value end
    input:ClearFocus()
    Refresh()
    if changed and apply then apply() end
    if changed then ns.Print(label .. "已保存：" .. formatValue(value)) end
  end

  page.refresh[#page.refresh + 1] = Refresh
  input:SetScript("OnEditFocusGained", function(self)
    editing = true
    confirmButton:SetEnabled(true)
    self:HighlightText()
  end)
  input:SetScript("OnTextChanged", function(_, userInput)
    if userInput then
      editing = true
      confirmButton:SetEnabled(true)
    end
  end)
  input:SetScript("OnEscapePressed", function(self)
    editing = false
    self:ClearFocus()
    Refresh()
  end)
  input:SetScript("OnEnterPressed", Save)
  confirmButton:SetScript("OnClick", Save)
  page.y = page.y - 33
end

local function NumberSlider(page, label, getDB, key, apply, min, max, step, default)
  Label(page, "GameFontHighlight", label, 20, page.y - 5)
  local slider = CreateFrame("Slider", nil, page)
  slider:SetPoint("TOPLEFT", 230, page.y + 1)
  slider:SetSize(142, 26)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(min, max)
  slider:SetValueStep(step)
  slider:SetObeyStepOnDrag(true)
  slider:EnableMouse(true)

  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(4)
  track:SetColorTexture(0.32, 0.37, 0.44, 1)
  slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  slider:GetThumbTexture():SetSize(22, 26)
  local valueText = Label(page, "GameFontHighlight", "", 384, page.y - 5)
  local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  reset:SetPoint("TOPLEFT", 431, page.y)
  reset:SetSize(82, 24)
  reset:SetText("恢复默认")

  local refreshing = false
  local function Refresh()
    local db = getDB()
    local value = db and db[key]
    refreshing = true
    slider:SetEnabled(value ~= nil)
    reset:SetEnabled(value ~= nil)
    slider:SetValue(value or min)
    valueText:SetText(value ~= nil and tostring(value) or "—")
    refreshing = false
  end

  local function Save(value)
    local db = getDB()
    if not db then return end
    value = tonumber(string.format("%.2f", value))
    valueText:SetText(tostring(value))
    if db[key] == value then return end
    db[key] = value
    if apply then apply() end
  end

  slider:SetScript("OnValueChanged", function(_, value)
    if not refreshing then Save(value) end
  end)
  reset:SetScript("OnClick", function()
    local value = type(default) == "function" and default() or default
    if type(value) ~= "number" then return end
    Save(math.max(min, math.min(max, value)))
    Refresh()
  end)
  page.refresh[#page.refresh + 1] = Refresh
  Refresh()
  page.y = page.y - 33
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
    if PageIsShown(page) then
      for _, refresh in ipairs(page.refresh) do refresh() end
    end
  end
end

local function CreateCooldownEntryPicker(page, mode)
  if mode.title then Label(page, "GameFontNormal", mode.title, 20, page.y - 52) end
  Label(page, "GameFontDisable", mode.hint, 20, page.y - 72)

  local top = page.y - 94
  local content = CreateFrame("Frame", nil, page)
  content:SetPoint("TOPLEFT", page, "TOPLEFT", 20, top)
  content:SetSize(1, 1)

  local size, gap = 38, 8
  local headings, buttons = {}, {}
  for i, name in ipairs(mode.groups) do
    headings[i] = Label(content, "GameFontNormal", name, 0, 0)
  end
  local empty = Label(content, "GameFontDisable", mode.emptyText or "原生冷却组暂无候选项目。", 0, -4)

  local function RefreshButton(button)
    local selected = mode.isSelected(button.entry)
    local marked = selected
    if mode.isMarked then marked = mode.isMarked(button.entry) end
    local dimmed = mode.dimUnselected and not marked or false
    if mode.isDimmed then dimmed = mode.isDimmed(button.entry) end
    button.icon:SetDesaturated(not not dimmed)
    button.icon:SetAlpha(dimmed and 0.48 or 1)
    local showVoice = mode.voiceBadge and mode.voiceBadge(button.entry)
    button.markBackground:SetShown(not not showVoice)
    button.mark:SetShown(not not showVoice)
    if showVoice then
      button.mark:SetAtlas(marked and "voicechat-icon-speaker" or "voicechat-icon-speaker-mute")
    end
    if button.swatch then
      local r, g, b = unpack(mode.color(button.entry))
      button.swatch.tint:SetColorTexture(r, g, b, 1)
    end
    if mode.isMarked and selected then
      ns.SetBorderColor(button.border, 1, 0.82, 0.25, 1)
    elseif marked then
      ns.SetBorderColor(button.border, 0.30, 0.82, 0.42, 1)
    else
      ns.SetBorderColor(button.border, 0.34, 0.37, 0.41, 0.8)
    end
  end

  local function ShowTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(button.entry.name or "冷却项目")
    GameTooltip:AddLine(mode.status(button.entry), 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end

  local function CreateButton()
    local button = CreateFrame("Button", nil, content)
    button:SetSize(size, size)
    if mode.rightClick then button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon = icon
    button.border = ns.AddBorder(button, 1, 0.34, 0.37, 0.41, 0.8)
    local markBackground = button:CreateTexture(nil, "OVERLAY", nil, 0)
    markBackground:SetColorTexture(0.04, 0.05, 0.07, 0.88)
    markBackground:SetSize(20, 20)
    markBackground:SetPoint("BOTTOMRIGHT", -1, 1)
    button.markBackground = markBackground
    local mark = button:CreateTexture(nil, "OVERLAY", nil, 1)
    mark:SetSize(16, 16)
    mark:SetPoint("CENTER", markBackground, "CENTER")
    button.mark = mark
    if mode.color then
      local swatch = CreateFrame("Button", nil, button)
      swatch:SetSize(16, 16)
      swatch:SetPoint("BOTTOMRIGHT", -1, 1)
      local tint = swatch:CreateTexture(nil, "ARTWORK")
      tint:SetAllPoints()
      swatch.tint = tint
      ns.AddBorder(swatch, 2, 0.04, 0.05, 0.07, 1)
      swatch:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
      swatch:SetScript("OnClick", function() mode.selectColor(button.entry) end)
      button.swatch = swatch
    end
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self, mouseButton)
      mode.onClick(self.entry, mouseButton)
      for _, existing in ipairs(buttons) do
        if existing:IsShown() then RefreshButton(existing) end
      end
      ShowTooltip(self)
    end)
    return button
  end

  local function Refresh()
    local layout = mode.readLayout()
    if mode.onRefresh then mode.onRefresh(layout) end
    local width = math.max(1, page:GetWidth() - 40)
    local columns = math.max(1, math.floor((width + gap) / (size + gap)))
    content:SetWidth(width)
    local y, count = 4, 0
    for group, heading in ipairs(headings) do
      local entries = layout and layout[group] or {}
      heading:SetShown(#entries > 0)
      if #entries > 0 then
        heading:ClearAllPoints()
        heading:SetPoint("TOPLEFT", 0, -y)
        y = y + 22
        for i, entry in ipairs(entries) do
          count = count + 1
          local button = buttons[count] or CreateButton()
          buttons[count] = button
          button.entry = entry
          button.icon:SetTexture(entry.texture)
          button:ClearAllPoints()
          button:SetPoint("TOPLEFT", (i - 1) % columns * (size + gap),
            -y - math.floor((i - 1) / columns) * (size + gap))
          RefreshButton(button)
          button:Show()
        end
        y = y + math.ceil(#entries / columns) * (size + gap) + 7
      end
    end
    for i = count + 1, #buttons do
      buttons[i]:Hide()
      buttons[i].entry = nil
    end
    empty:SetShown(count == 0)
    local height = math.max(24, y)
    content:SetHeight(height)
    local scroll = page.scroll
    page:SetHeight(math.max(scroll:GetHeight(), -top + height + 20))
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()))
  end

  page.refresh[#page.refresh + 1] = Refresh
  return Refresh
end

local function CreateVoiceEntryPicker(page)
  CreateCooldownEntryPicker(page, {
    title = "播报项目", hint = "点击图标切换语音，扬声器显示播报状态。",
    groups = { "重要技能", "效能技能", "物品冷却" },
    readLayout = ns.KeyCooldowns_GetVoiceLayout,
    isSelected = ns.KeyCooldowns_IsVoiceEntryEnabled,
    voiceBadge = function() return true end,
    dimUnselected = true,
    status = function(entry)
      return ns.KeyCooldowns_IsVoiceEntryEnabled(entry) and "语音已开启，点击关闭" or "语音已关闭，点击开启"
    end,
    onClick = function(entry)
      ns.KeyCooldowns_SetVoiceEntryEnabled(entry, not ns.KeyCooldowns_IsVoiceEntryEnabled(entry))
    end,
  })
end

local function CreateKeyCooldownLayoutEditor(page)
  local P = ns.Platform
  local supportsVoice = P.Supports.CooldownVoice
  local groups = { "重要技能", "效能技能", "物品冷却", "未追踪" }
  local selected
  local selection = Label(page, "GameFontHighlight", "冷却组 · 请选择一个技能或物品", 20, page.y - 52)
  local actions = {}
  local voiceButton, Refresh
  local function RefreshActions()
    local writable = P.CanEditKeyCooldownLayout()
    local label = selected and ((selected.name or "冷却项目") .. " · " .. groups[selected.group]) or "请选择一个技能或物品"
    if not writable then label = label .. "（分组编辑需脱战）" end
    selection:SetText("冷却组 · " .. label)
    for group, button in ipairs(actions) do
      button:SetEnabled(writable and selected and selected.group ~= group and selected.targets[group] or false)
    end
    if voiceButton then
      local available = selected and selected.group ~= 4
      voiceButton:SetEnabled(not not available)
      voiceButton:SetText(available and ns.KeyCooldowns_IsVoiceEntryEnabled(selected) and "关闭语音" or "开启语音")
    end
  end
  for group, name in ipairs(groups) do
    local destination = group
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetSize(82, 25)
    button:SetPoint("TOPLEFT", 20 + (group - 1) * 88, page.y - 72)
    button:SetText(name)
    button:SetEnabled(false)
    button:SetScript("OnClick", function()
      if not selected then return end
      local ok, reason = P.SetKeyCooldownGroup(selected.id, destination)
      if not ok then ns.Print(reason) end
      ns.KeyCooldowns_Refresh()
    end)
    actions[group] = button
  end
  if supportsVoice then
    voiceButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    voiceButton:SetSize(96, 25)
    voiceButton:SetPoint("LEFT", actions[#groups], "RIGHT", 10, 0)
    voiceButton:SetEnabled(false)
    voiceButton:SetText("开启语音")
    voiceButton:SetScript("OnClick", function()
      if not selected or selected.group == 4 then return end
      ns.KeyCooldowns_SetVoiceEntryEnabled(selected, not ns.KeyCooldowns_IsVoiceEntryEnabled(selected))
      Refresh()
    end)
  end
  page.y = page.y - 32
  Refresh = CreateCooldownEntryPicker(page, {
    hint = supportsVoice and "左键选择后移动分组，右键切换语音，扬声器显示播报状态。" or "点击图标选择，再点击上方分组移动。",
    groups = groups,
    readLayout = P.ReadKeyCooldownCandidates,
    isSelected = function(entry) return selected and selected.id == entry.id end,
    voiceBadge = supportsVoice and function(entry) return entry.group ~= 4 end or nil,
    isMarked = supportsVoice and function(entry)
      return entry.group ~= 4 and ns.KeyCooldowns_IsVoiceEntryEnabled(entry)
    end or nil,
    isDimmed = supportsVoice and function(entry)
      return entry.group ~= 4 and not ns.KeyCooldowns_IsVoiceEntryEnabled(entry)
    end or nil,
    rightClick = supportsVoice,
    status = function(entry)
      if not supportsVoice then return groups[entry.group] .. " · 点击选择" end
      if entry.group == 4 then return "未追踪 · 加入冷却组后可配置语音" end
      local state = ns.KeyCooldowns_IsVoiceEntryEnabled(entry) and "语音已开启" or "语音已关闭"
      return groups[entry.group] .. " · " .. state .. " · 右键切换"
    end,
    onClick = function(entry, mouseButton)
      selected = entry
      if supportsVoice and mouseButton == "RightButton" and entry.group ~= 4 then
        ns.KeyCooldowns_SetVoiceEntryEnabled(entry, not ns.KeyCooldowns_IsVoiceEntryEnabled(entry))
      end
      RefreshActions()
    end,
    onRefresh = function(layout)
      local id = selected and selected.id
      selected = nil
      if id then
        for _, entries in ipairs(layout or {}) do
          for _, entry in ipairs(entries) do
            if entry.id == id then selected = entry end
          end
        end
      end
      RefreshActions()
    end,
  })
  page:RegisterEvent("PLAYER_REGEN_DISABLED")
  page:RegisterEvent("PLAYER_REGEN_ENABLED")
  page:HookScript("OnEvent", function(_, event)
    if PageIsShown(page) and (event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED") then Refresh() end
  end)
end

local function CreateKeyCooldownsPage()
  local scrollable = ns.Platform.Supports.KeyCooldownEditing or ns.Platform.Supports.CooldownVoice
  local page = Page("NukeBox · 关键技能", "队列随原生冷却设置更新。数值输入后点击确定或按回车保存。", scrollable)
  Check(page, "显示个人冷却队列", ns.KeyCooldowns_GetConfig, "enabled", ns.KeyCooldowns_Refresh)
  Check(page, "锁定冷却组位置（解锁后整体拖动）", ns.KeyCooldowns_GetConfig, "locked", ns.KeyCooldowns_Refresh)
  NumberSlider(page, "冷却组背景不透明度 (%)", ns.KeyCooldowns_GetConfig, "backgroundOpacity",
    ns.KeyCooldowns_ApplyBackgroundOpacity, 0, 100, 1, ns.KeyCooldownDefaults.backgroundOpacity)
  Check(page, "锁定冷却就绪提示位置（解锁后拖动提示框）", ns.KeyCooldowns_GetConfig, "centerLocked", ns.KeyCooldowns_ApplyCenterSettings)
  NumberSlider(page, "冷却就绪提示时长（秒）", ns.KeyCooldowns_GetConfig, "centerDuration", ns.KeyCooldowns_ApplyCenterSettings, 0.5, 10, 0.1, ns.KeyCooldownDefaults.centerDuration)
  local voiceTest
  if ns.Platform.Supports.CooldownVoice then
    Check(page, "冷却语音播报", ns.KeyCooldowns_GetConfig, "voice")
    NumberSlider(page, "语音速度（0 为正常）", ns.KeyCooldowns_GetConfig, "voiceRate", ns.Options_Refresh, -10, 10, 1, ns.KeyCooldownDefaults.voiceRate)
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
        if PageIsShown(page) then RefreshDialog() end
      end)
      page.y = page.y - 32
    end
    voiceTest = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    voiceTest:SetSize(92, 25)
    voiceTest:SetText("测试语音")
    voiceTest:SetScript("OnClick", ns.KeyCooldowns_TestVoice)
  end

  local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  button:SetSize(82, 25)
  button:SetPoint("TOPLEFT", 20, page.y - 8)
  button:SetText("预览")
  local preview = ns.KeyCooldowns_CreatePreview(page)
  preview:SetPoint("LEFT", button, "RIGHT", 14, 0)
  button:SetScript("OnClick", function() ns.KeyCooldowns_PlayPreview(preview) end)
  if voiceTest then
    voiceTest:SetPoint("LEFT", preview, "RIGHT", 18, 0)
  end
  if ns.Platform.Supports.KeyCooldownEditing then
    CreateKeyCooldownLayoutEditor(page)
  elseif voiceTest then
    CreateVoiceEntryPicker(page)
  end
  Settings.RegisterCanvasLayoutSubcategory(category, page.optionsRoot or page, "关键技能")
end

local function CreateSpellProcPalette(page, getEntry)
  local colors = {
    { "红橙（默认）", 255, 115, 42 },
    { "红色", 255, 72, 82 },
    { "金色", 255, 205, 64 },
    { "绿色", 72, 224, 115 },
    { "青色", 63, 222, 218 },
    { "蓝色", 83, 153, 255 },
    { "紫色", 178, 112, 255 },
    { "粉色", 255, 124, 200 },
    { "白色", 255, 255, 255 },
  }
  local title = Label(page, "GameFontNormal", "", 20, page.y - 4)
  local buttons = {}
  for index, preset in ipairs(colors) do
    local name, r, g, b = unpack(preset)
    local color = { r / 255, g / 255, b / 255 }
    local button = CreateFrame("Button", nil, page)
    button:SetSize(24, 24)
    button:SetPoint("TOPLEFT", 20 + (index - 1) * 31, page.y - 24)
    local fill = button:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(color[1], color[2], color[3], 1)
    button.border = ns.AddBorder(button, 2, 0.35, 0.38, 0.43, 1)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    button.color = color
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(name)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
      local entry = getEntry()
      if not entry then return end
      ns.SpellProcs_SetColor(entry, color)
      ns.Options_Refresh()
    end)
    buttons[index] = button
  end
  page.refresh[#page.refresh + 1] = function()
    local entry = getEntry()
    title:SetText(entry and ("提示颜色 · " .. entry.name) or "提示颜色")
    local current = ns.SpellProcs_GetColor(entry)
    for _, button in ipairs(buttons) do
      local color = button.color
      local selected = entry and current[1] == color[1] and current[2] == color[2] and current[3] == color[3]
      if selected then
        ns.SetBorderColor(button.border, 1, 1, 1, 1)
      else
        ns.SetBorderColor(button.border, 0.35, 0.38, 0.43, 1)
      end
      button:SetEnabled(entry ~= nil)
    end
  end
  page.y = page.y - 58
end

local function CreateSpellProcsPage()
  local P = ns.Platform
  local config = { opacity = P.GetSpellProcOpacity() }
  local function DB() return config end
  local function Apply()
    if not P.SetSpellProcOpacity(config.opacity) then
      ns.Print("游戏法术警报设置尚未就绪，请稍后重试")
    end
    ns.Options_Refresh()
    if P.Supports.SpellProcAlerts then ns.SpellProcs_Refresh() end
  end
  local page = Page("NukeBox · 触发技能", "原生警报和插件补充提示共用不透明度。", P.Supports.SpellProcAlerts)
  page.refresh[#page.refresh + 1] = function()
    config.opacity = P.GetSpellProcOpacity()
  end
  NumberSlider(page, "法术警报不透明度 (%)", DB, "opacity", Apply, 0, 100, 1, P.GetDefaultSpellProcOpacity)
  if P.Supports.SpellProcAlerts then
    local colorEntry, colorID
    page.refresh[#page.refresh + 1] = function()
      local entries = ns.SpellProcs_GetEntries()[1]
      colorEntry = entries[1]
      for _, entry in ipairs(entries) do
        if entry.id == colorID then
          colorEntry = entry
          break
        end
      end
    end
    CreateSpellProcPalette(page, function() return colorEntry end)
    local preview = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    preview:SetSize(120, 25)
    preview:SetPoint("TOPLEFT", 20, page.y)
    preview:SetText("预览弧线提示")
    preview:SetScript("OnClick", function() ns.SpellProcs_Preview(colorEntry) end)
    page.y = page.y - 20
    CreateCooldownEntryPicker(page, {
      title = "当前职业触发技能",
      hint = "左键开关，右键预览。点图标色块选技能，再在上方选色。",
      groups = { "技能与触发增益" },
      emptyText = "当前职业暂无已识别的触发技能。",
      readLayout = ns.SpellProcs_GetEntries,
      isSelected = ns.SpellProcs_IsEnabled,
      dimUnselected = true,
      rightClick = true,
      color = ns.SpellProcs_GetColor,
      selectColor = function(entry)
        colorID = entry.id
        ns.Options_Refresh()
      end,
      status = function(entry)
        return ns.SpellProcs_IsEnabled(entry) and "补充提示已开启 · 左键关闭" or "补充提示已关闭 · 左键开启"
      end,
      onClick = function(entry, mouseButton)
        if mouseButton == "RightButton" then ns.SpellProcs_Preview(entry)
        else ns.SpellProcs_Toggle(entry) end
      end,
    })
  end
  page:RegisterEvent("CVAR_UPDATE")
  page:SetScript("OnEvent", function()
    if PageIsShown(page) then ns.Options_Refresh() end
  end)
  Settings.RegisterCanvasLayoutSubcategory(category, page.optionsRoot or page, "触发技能")
end

local function CreateOtherPage()
  local page = Page("NukeBox · 其他", "在此设置战场排队和墓地复活倒计时。")
  if ns.Platform.Supports.QueueInviteTimer then
    local function QueueDB() return NukeBoxDB.queueTimer end
    Check(page, "显示战场排队倒计时", QueueDB, "enabled", ns.QueueTimer_ApplySettings)
    Check(page, "锁定排队倒计时位置（解锁后拖动）", QueueDB, "locked", ns.QueueTimer_ApplySettings)
  end
  if ns.Platform.Supports.GraveyardTimer then
    local function GraveyardDB() return NukeBoxDB.graveyardTimer end
    Check(page, "显示墓地复活倒计时", GraveyardDB, "enabled", ns.Graveyard_ApplySettings)
    Check(page, "锁定墓地倒计时位置（解锁后拖动）", GraveyardDB, "locked", ns.Graveyard_ApplySettings)
  end
  Settings.RegisterCanvasLayoutSubcategory(category, page, "其他")
end

local function AddBattlegroundPages()
  for _, battleground in ipairs(ns.Platform.Battlegrounds or {}) do
    local function DB() return NukeBoxDB.battlegrounds[battleground.key] end
    local page = Page("NukeBox · " .. battleground.label, "显示选项与对应的全局开关同时生效。")
    Check(page, "显示敌方面板", DB, "enemies", ns.Settings_ApplyPanels)
    Check(page, "显示队友面板", DB, "allies", ns.Settings_ApplyPanels)
    if battleground.title and ns.Platform.Supports.ObjectiveTimers then
      Check(page, battleground.key == "warsong" and "显示战术快速提示" or "显示资源争夺倒计时", DB, "objectives", ns.ObjectiveTimers_ApplyVisibility)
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

  local page = Page("NukeBox · 战场面板", "输入后点击确定或按回车保存。战斗中的布局变更会在脱战后生效。")
  Check(page, "锁定面板位置", DB, "locked")
  Check(page, "显示敌方面板", Enemies, "enabled", panels)
  Check(page, "显示队友面板", Allies, "enabled", panels)
  NumberSlider(page, "敌方面板缩放", Enemies, "scale", panels, 0.5, 2, 0.05, ns.GetSettingDefault("scale", "enemies"))
  NumberSlider(page, "队友面板缩放", Allies, "scale", panels, 0.5, 2, 0.05, ns.GetSettingDefault("scale", "allies"))
  NumberSlider(page, "敌方面板不透明度 (%)", Enemies, "opacity", panels, 0, 100, 1, ns.GetSettingDefault("opacity", "enemies"))
  NumberSlider(page, "队友面板不透明度 (%)", Allies, "opacity", panels, 0, 100, 1, ns.GetSettingDefault("opacity", "allies"))
  NumberSlider(page, "紧凑模式起始人数", DB, "compactAt", panels, 1, 41, 1, ns.GetSettingDefault("compactAt"))
  local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  reset:SetSize(160, 26)
  reset:SetPoint("TOPLEFT", 20, page.y - 12)
  reset:SetText("重置所有设置和位置")
  reset:SetScript("OnClick", ns.Settings_Reset)
  category = Settings.RegisterCanvasLayoutCategory(page, addonName)
  Settings.RegisterAddOnCategory(category)
  AddBattlegroundPages()

  page = Page("NukeBox · 职业标记", "输入后点击确定或按回车保存。自动开启的姓名板会在离开战场时恢复。")
  Check(page, "启用职业标记", Markers, "enabled", ns.Settings_ApplyMarkers)
  Check(page, "显示敌方标记", Markers, "showEnemies", ns.Settings_ApplyMarkers)
  Check(page, "显示友方标记（需要客户端支持）", Markers, "showAllies", ns.Settings_ApplyMarkers)
  Check(page, "在战场中自动开启姓名板", Markers, "manageCVars", ns.Settings_ApplyMarkers)
  NumberSlider(page, "图标大小", Markers, "size", markers, 16, 64, 1, ns.GetSettingDefault("size", "markers"))
  NumberSlider(page, "垂直偏移", Markers, "offsetY", markers, -64, 128, 1, ns.GetSettingDefault("offsetY", "markers"))
  NumberSlider(page, "不透明度", Markers, "alpha", markers, 0, 1, 0.05, ns.GetSettingDefault("alpha", "markers"))
  NumberSlider(page, "当前目标的图标缩放", Markers, "targetScale", markers, 1, 2, 0.05, ns.GetSettingDefault("targetScale", "markers"))
  Color(page, "敌方边框颜色", "enemyColor", Markers, markers)
  Color(page, "友方边框颜色", "allyColor", Markers, markers)
  Settings.RegisterCanvasLayoutSubcategory(category, page, "职业标记")

  page = Page("NukeBox · 治疗", "配置友方姓名板的治疗视图和战场治疗列表。")
  Check(page, "友方治疗视图", Markers, "healingView", ns.Settings_ApplyHealingView)
  if ns.Platform.Supports.HealingGroupRange then
    local function HealingList() return NukeBoxDB.healingList end
    Check(page, "锁定治疗列表位置", HealingList, "locked", ns.Allies_ApplyHealingListPosition)
  end
  Settings.RegisterCanvasLayoutSubcategory(category, page, "治疗")

  if ns.Platform.Supports.KeyCooldowns then CreateKeyCooldownsPage() end
  if ns.Platform.Supports.SpellProcs then CreateSpellProcsPage() end
  if ns.Platform.Supports.QueueInviteTimer or ns.Platform.Supports.GraveyardTimer then CreateOtherPage() end
end

function ns.Options_Open()
  Settings.OpenToCategory(category:GetID())
end
