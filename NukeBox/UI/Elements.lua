local addonName, ns = ...

local P = ns.Platform

local STATUS_SUFFIX = { offline = " 离线", dead = " 死亡" }

function ns.Row_SetCompact(row, compact, height)
  row.compact = compact
  row.health:SetHeight((compact and height or 24) - 2)
  row.classIcon:SetShown(not compact)
  row.classIcon:SetSize(18, 18) -- health bar is 22px when not compact
  row.pctText:SetShown(not compact)
  row.raidIcon:SetSize(compact and 12 or 16, compact and 12 or 16)
  row.flagIcon:SetSize(compact and 12 or 18, compact and 12 or 18)
  row.nameText:ClearAllPoints()
  if compact then
    row.nameText:SetPoint("LEFT", row.health, "LEFT", 3, 0)
  else
    row.nameText:SetPoint("LEFT", row.classIcon, "RIGHT", 4, 0)
  end
  row.nameText:SetPoint("RIGHT", row.health, "RIGHT", compact and -31 or -69, 0)
  if compact then row.cast:Hide() end
end

local function SetClassVisuals(row, rec)
  local r, g, b = P.ClassColor(rec.classToken)
  row.health:SetStatusBarColor(r, g, b)
  row.health.bg:SetVertexColor(r * 0.25, g * 0.25, b * 0.25)
  if not P.ClassIcon(rec.classToken, row.classIcon) then
    row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    row.classIcon:SetTexCoord(0, 1, 0, 1)
  end
end

function ns.Row_UpdateHealth(row)
  local rec = row.rec
  local unit = rec and rec.unit
  if not unit then
    row.pctText:SetText("")
    return
  end
  P.SetHealth(row.health, unit)
  if not row.compact then row.pctText:SetText(P.HealthPercentText(unit) or "") end
  if rec.isAlly then
    local suffix = STATUS_SUFFIX[P.UnitStatus(unit)]
    row.nameText:SetText(suffix and rec.name .. suffix or rec.name)
    if suffix then
      row.health:SetStatusBarColor(0.4, 0.4, 0.4)
    else
      local r, g, b = P.ClassColor(rec.classToken)
      row.health:SetStatusBarColor(r, g, b)
    end
  end
end

function ns.Row_UpdateCast(row)
  local rec = row.rec
  local cast = row.cast
  if row.compact or not NukeBoxDB.showCast or not rec or not rec.unit or rec.isAlly then
    cast:Hide()
    return
  end
  local duration, direction, text, texture, isChannel = P.CastInfo(rec.unit)
  if not duration then
    cast:Hide()
    return
  end
  cast:SetStatusBarColor(isChannel and 0.3 or 1, isChannel and 0.8 or 0.7, isChannel and 0.3 or 0)
  cast:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, direction)
  cast.text:SetText(text)
  cast.icon:SetTexture(texture)
  cast:Show()
end

function ns.Row_UpdateRaidIcon(row)
  local rec = row.rec
  if rec and rec.unit and P.SetRaidIcon(row.raidIcon, rec.unit) then
    row.raidIcon:Show()
  else
    row.raidIcon:Hide()
  end
end

function ns.Row_UpdateState(row)
  local rec = row.rec
  if not rec then return end
  row.flagIcon:SetShown(rec.carrier and true or false)
  local isTarget = ns.targetKey ~= nil and ns.targetKey == rec.key
  if isTarget then
    ns.SetBorderColor(row.highlight, 1, 0.82, 0)
    ns.SetBorderShown(row.highlight, true)
  elseif rec.carrier then
    ns.SetBorderColor(row.highlight, 1, 0.5, 0)
    ns.SetBorderShown(row.highlight, true)
  else
    ns.SetBorderShown(row.highlight, false)
  end
end

function ns.Row_UpdateScore(row)
  if not row.rec then return end
  local rec = row.rec
  local scored = rec.test and rec or ns.players[rec.key]
  if row.damage then
    if scored then
      row.damage:SetText(scored.damageText)
      row.healing:SetText(scored.healingText)
    else
      row.damage:SetText("—")
      row.healing:SetText("—")
    end
  end
  if row.rank then
    row.rank:SetText(scored and scored.rankText)
  end
end

function ns.Row_Refresh(row)
  local rec = row.rec
  if not rec then return end
  SetClassVisuals(row, rec)
  row.nameText:SetText(rec.name)
  ns.Row_UpdateScore(row)
  if rec.test then
    ns.TestMode_FillRow(row)
  else
    ns.Row_UpdateHealth(row)
    ns.Row_UpdateCast(row)
    ns.Row_UpdateRaidIcon(row)
  end
  ns.Row_UpdateState(row)
end

-- Called by Units when an enemy's best token changes.
function ns.UI_OnBindingChanged(rec)
  local row = rec.row
  if row and row.rec == rec then ns.Row_Refresh(row) end
end
