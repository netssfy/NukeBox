local addonName, ns = ...

local P = ns.Platform
local C_CVar = C_CVar
local InCombatLockdown = InCombatLockdown

local pending = nil -- "apply" | "restore"

local function db() return NukeBoxDB.markers end

local function Apply()
  local m = db()
  if not m.manageCVars or not m.enabled then return end
  local names = P.NameplateCVars
  if not m.savedCVars then
    m.savedCVars = {
      [names.enemies] = C_CVar.GetCVar(names.enemies),
      [names.allies] = C_CVar.GetCVar(names.allies),
    }
  end
  local enemies = m.showEnemies and "1" or m.savedCVars[names.enemies]
  local allies = m.showAllies and "1" or m.savedCVars[names.allies]
  if enemies then C_CVar.SetCVar(names.enemies, enemies) end
  if allies then C_CVar.SetCVar(names.allies, allies) end
end

local function Restore()
  local m = db()
  local saved = m.savedCVars
  if not saved then return end
  for name, value in pairs(saved) do
    if value ~= nil then C_CVar.SetCVar(name, value) end
  end
  m.savedCVars = nil
end

local function Run(action)
  if InCombatLockdown() then
    pending = action
    return
  end
  pending = nil
  if action == "apply" then Apply() else Restore() end
end

function ns.NameplateCVars_Enter()
  ns.NameplateCVars_Refresh()
  if not db().manageCVars then
    local names = P.NameplateCVars
    if C_CVar.GetCVar(names.enemies) ~= "1" then
      ns.Print("敌方姓名板未开启，职业标记不可见（/nb markers cvars on 可自动开启）")
    end
  end
end

function ns.NameplateCVars_Refresh()
  local m = db()
  Run(m.manageCVars and m.enabled and "apply" or "restore")
end

function ns.NameplateCVars_Leave()
  Run("restore")
end

function ns.NameplateCVars_OnRegenEnabled()
  if pending then Run(pending) end
end

-- After /reload or a disconnect outside a BG, restore leftovers.
function ns.NameplateCVars_OnLogin(inBattleground)
  if not inBattleground and db().savedCVars then Run("restore") end
end
