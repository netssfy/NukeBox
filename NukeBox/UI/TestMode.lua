local addonName, ns = ...

local random = math.random

local CLASSES = { "WARRIOR", "MAGE", "PRIEST", "DRUID", "SHAMAN", "HUNTER", "ROGUE", "WARLOCK", "PALADIN" }
local FIRST = { "Aria", "Borin", "Cela", "Dorn", "Elia", "Fenn", "Gara", "Holt", "Iris", "Jory" }
local LAST = { "Stone", "Vale", "Frost", "Ash", "Reed", "Thorn" }
local SPELLS = { "Polymorph", "Fear", "Frostbolt", "Flash Heal", "Healing Wave", "Aimed Shot" }

ns.testMode = false

local function FakeList(n, isAlly)
  local list = {}
  for i = 1, n do
    local damage, healing, rank = random(0, 650000), random(0, 250000), random(0, 14)
    list[i] = {
      key = "test" .. (isAlly and "a" or "e") .. i,
      name = FIRST[random(#FIRST)] .. " " .. LAST[random(#LAST)],
      classToken = CLASSES[random(#CLASSES)],
      isAlly = isAlly,
      isEnemy = not isAlly,
      test = true,
      units = {},
      unit = (random() > 0.3) and "test" or nil,
      carrier = not isAlly and i == 1,
      damageValue = damage, healingValue = healing, rankValue = rank,
      damageText = ns.Platform.Supports.ScoreTotals and ns.Platform.FormatScoreTotal(damage),
      healingText = ns.Platform.Supports.ScoreTotals and ns.Platform.FormatScoreTotal(healing),
      rankText = ns.Platform.Supports.ScoreRank and ns.Platform.FormatScoreRank(rank),
    }
  end
  table.sort(list, function(a, b)
    if a.classToken ~= b.classToken then return a.classToken < b.classToken end
    return a.name < b.name
  end)
  return list
end

-- Fake rows have no unit: never touch Unit* APIs here.
function ns.TestMode_FillRow(row)
  local rec = row.rec
  row.health:SetMinMaxValues(0, 100)
  row.health:SetValue(rec.unit and random(5, 100) or 100)
  row.pctText:SetText(row.compact and "" or (rec.unit and string.format("%d%%", random(5, 100)) or ""))
  row.raidIcon:Hide()
  if not rec.isAlly and not row.compact and NukeBoxDB.showCast and rec.unit and random() > 0.6 then
    row.cast:SetMinMaxValues(0, 1)
    row.cast:SetValue(random())
    row.cast.text:SetText(SPELLS[random(#SPELLS)])
    row.cast.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    row.cast:Show()
  else
    row.cast:Hide()
  end
end

function ns.TestMode_Toggle(n)
  if InCombatLockdown() then
    ns.Print("战斗中无法切换测试模式")
    return
  end
  if ns.testMode and not n then
    ns.testMode = false
    ns.Core_Refresh()
    ns.Print("测试模式：关")
    return
  end
  n = n or 10
  ns.testMode = true
  ns.testBattlegroundKey = n == 40 and "alterac" or (n == 15 and "arathi" or "warsong")
  local enemies, allies = FakeList(n, false), FakeList(n, true)
  for _, panel in pairs({ ns.enemyPanel, ns.allyPanel }) do
    ns.Panel_EnsureRows(panel, n)
  end
  ns.Panel_SetList(ns.enemyPanel, enemies)
  ns.Panel_SetList(ns.allyPanel, allies)
  ns.Core_UpdatePanelVisibility()
  ns.Print(string.format("测试模式：开（%d 人）。/nb test 关闭", n))
end
