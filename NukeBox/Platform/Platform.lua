local addonName, ns = ...

-- Abstraction layer. Business code (Logic/, UI/) only talks to ns.Platform.
-- Each Platform/<Client>.lua fills in the functions below and returns early
-- when its client is not the active one.
--
-- Contract:
--   client                      "forever" | "retail" (debug print only)
--   Supports.CarrierUnits       arenaN tokens identify BG objective carriers
--   Supports.CastDuration       Unit*Duration + StatusBar:SetTimerDuration
--   Supports.HealthPercentText  UnitHealthPercent with a 0..100 curve
--   Supports.FriendlyNameplates friendly plates are addon-accessible (runtime)
--   IsInBattleground()          bool
--   BattlegroundSize()          max players per team for the current BG
--   RequestScores()             ask the server for scoreboard data
--   ReadScoreboard()            array of { key, displayName, classToken, isEnemy } or nil
--   ResetMatch()                forget cached per-match state (ally faction)
--   UnitKey(unit)               roster key or nil
--   IsMatchComplete()           bool
--   TargetMacro(name) / FocusMacro(name)
--   GroupSize()                 raid member count
--   GetNamePlateFrame(unit)     addon-accessible plate or nil
--   IsPlayerUnit(unit)          plain bool or nil
--   UnitClassToken(unit)        plain class token or nil
--   UnitSide(unit)              "enemy" | "ally" | nil
--   ClassIcon(token, texture)   apply class icon to a Texture; false if unknown
--   ClassColor(token)           r, g, b (grey fallback)
--   SetHealth(bar, unit)        pass health straight to a StatusBar
--   HealthPercentText(unit)     possibly-secret string or nil
--   CastInfo(unit)              duration, direction, text, texture, isChannel | nil
--   SetRaidIcon(texture, unit)  true when shown
--   NameplateCVars              { enemies = name, allies = name }
--   CarrierUnits                list of arenaN tokens to scan

ns.Platform = {
  Supports = {},
}
