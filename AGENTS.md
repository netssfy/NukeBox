# Repository Guidelines

## Project Overview
NukeBox is meant to be a set of PvP addons for World of Warcraft (`README.md`). It is licensed under Apache 2.0 (`LICENSE`).

**Current state:** one addon, `NukeBox/` (WoW Forever, `## Interface: 16001`). See `specs/README.md` for the feature and platform specs. No tests, no build config, no scripts.

## Documentation Maintenance

- Before every commit, review the staged changes for README impact. Update any affected README sections and stage them in the same commit.
- Every update must include a corresponding spec update. Write or revise the spec before implementing the change.
- Extend the existing spec when the change belongs to an existing feature. Add a numbered spec and index entry for a distinct feature or a shared feature that spans multiple specs.
- Record the intended behavior, relevant implementation details and how to verify the change. Mark client behavior that still needs in-game verification.
- Document every new user-facing feature in `README.md`. When an existing feature changes, update any affected README instructions, specs, and other documentation in the same change. Check the feature description, settings, commands, and verification steps against the implementation before finishing.

## Architecture & Data Flow
One addon, `NukeBox/`, loaded by `NukeBox/NukeBox.toc` in this order:
- `Platform/Platform.lua`: contract comment + `ns.Platform = { Supports = {} }`.
- `Platform/Forever.lua`: Forever API layer (scoreboard, `UnitKey`, click macros, health/cast/raid-icon widgets, `Supports` flags). Returns early off Forever.
- `Logic/Roster.lua`: scoreboard → `ns.players[key]`, sorted `ns.enemyOrder`, class summary.
- `Logic/Units.lua`: binds unit tokens (arena > nameplate > target > focus) to enemy records; `ns.tokenToRec`.
- `Logic/NameplateCVars.lua`: turns nameplates on in BGs and restores them after.
- `UI/Frames.lua`: panels and rows (secure button + non-secure `content` child), combat-queued layout.
- `UI/Elements.lua`: per-row health / cast / raid icon / carrier / target highlight / scoreboard totals.
- `UI/Allies.lua`: ally panel from `raidN` tokens.
- `UI/Markers.lua`: class markers parented to nameplates.
- `UI/TestMode.lua`: fake rows for `/nb test`.
- `UI/KeyCooldowns.lua`: configured player cooldowns, countdowns and finish effects.
- `UI/Options.lua`: game settings pages.
- `UI/Graveyard.lua`: local battleground resurrection countdown.
- `UI/ObjectiveTimers.lua`: movable capture countdown panel for battleground objectives.
- `UI/Controls.lua`: movable control bar and native battlefield map switch.
- `Core.lua`: `NukeBoxDB` defaults, event routing, activate/deactivate on BG enter/leave, `/nb` slash command.

General rules:
- Event-driven flow: create a frame, `RegisterEvent(...)`, and dispatch in `OnEvent`. Target **WoW Forever first** (1.60.x, `## Interface: 16001`; detect with `WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`). Forever runs the Retail Midnight 12.x API, and Retail (`120107`) is a later target. On both clients `COMBAT_LOG_EVENT_UNFILTERED` is **not available** to addons, and most enemy unit data in a PvP match is a secret value. Read `specs/platform/forever.md` and `specs/platform/retail-midnight.md` before designing any PvP feature. Typical events: `UPDATE_BATTLEFIELD_SCORE`, `ARENA_OPPONENT_UPDATE`, `NAME_PLATE_UNIT_ADDED/REMOVED`, `UNIT_HEALTH`, `PLAYER_ENTERING_WORLD`.
- Settings that persist live in the SavedVariables globals declared in the `.toc`. Initialize them on `ADDON_LOADED` when `arg1 == addonName`.

### Multi-client layering
NukeBox must support more than one WoW client: WoW Forever now, Retail Midnight later, and possibly others. Code is split into three layers, and each layer calls only the layer directly below it:

| Layer | Responsibility | May touch WoW API directly? |
| ----- | -------------- | --------------------------- |
| Business logic (`Logic/`, `UI/`) | Feature behavior: roster, binding, layout, slash commands. Shared by every client. | No for anything that differs between clients. Widget APIs that behave the same on every target client (`CreateFrame`, `SetPoint`, `SetText`) are allowed. |
| Abstraction (`Platform/Platform.lua`) | A stable, client-neutral interface on `ns.Platform`: normalized data shapes, a name-identity function (`UnitKey`), event names, and capability flags (`ns.Platform.Supports.CarrierUnits`, `.CastDuration`, `.HealthPercentText`, `.FriendlyNameplates`). This layer documents its contract and is the only thing business logic sees. | Only through the API layer. |
| API (`Platform/<Client>.lua`, e.g. `Forever.lua`, `Retail.lua`) | Per-client implementations of the abstraction: the actual `C_PvP` / `UnitName` / scoreboard calls, name formats, and secret-value quirks. | Yes. This is the only place client-specific API calls live. |

Rules:
- Business logic never checks `WOW_PROJECT_ID`, `WOW_PROJECT_CAMELOT`, or the interface version. Client detection happens once, in the abstraction layer, which picks the matching API implementation at load.
- When a client cannot support a feature, the API layer reports it through a capability flag. Business logic then hides or disables the feature. Never fake data or add a no-op stub to pretend support.
- Prefer capability checks (does the API exist and return usable data?) over client checks. Use a client check only for real format differences, such as Forever's "First Surname" names versus Retail's `Name-Realm`.
- The abstraction contract states which return values may be secret. Callers apply the secret-value rules below and never assume a value is plain.
- New client support should mean adding one `Platform/<Client>.lua` and a TOC interface number, with no business-logic edits. If a change to the business layer is needed, first ask whether the abstraction is missing a concept.
- Multi-interface TOCs load every listed file on every client, so each `Platform/<Client>.lua` must return early when its client is not active.
- When a second NukeBox addon needs the same abstraction, move `Platform/` into a shared library addon (for example `NukeBox_Lib`, loaded via `## Dependencies`) instead of copying it.

## Key Directories
- `NukeBox/`: the addon (see Architecture).
- `specs/`: design docs (Chinese). `specs/README.md` is the index and naming convention. Feature specs are `specs/NNNN-<name>.md`, starting at `0001`. Per-client platform docs live in `specs/platform/<client>.md`, one per `Platform/<Client>.lua`, and `retail-midnight.md` is the baseline that the others diff against.

## Development Commands
None: no build, lint, test, or packaging tooling is configured. Manual testing:
- Install into the client: see `README.md` (macOS `ln -s`, Windows `mklink /J` junction or copy) into `World of Warcraft/_forever_/Interface/AddOns/NukeBox`.
- Run `/reload` in game, and use `/console scriptErrors 1` (or BugSack) to see errors.
- Outside a BG: `/nb test [10|15|40]` (fake panels), `/nb markers test` (markers on nearby player nameplates). Force PvP restrictions with `/console addonPvPMatchRestrictionsForced 1` and `/console addonCombatRestrictionsForced 1`.
- Syntax check without a Lua install (Redis embeds Lua 5.1): start `redis-server --port 6399 --daemonize yes`, then for each file `redis-cli -p 6399 EVAL 'local f,e=loadstring(ARGV[1]) return f and "ok" or e' 0 "$(cat FILE)"`.

If you add tooling, record the exact commands here (for example `luacheck .` or `busted`).

## Code Conventions & Common Patterns
Established by `NukeBox/`:
- Language: Lua 5.1, the WoW runtime. `.gitignore` is the GitHub Lua template.
- Use the per-file addon namespace `local addonName, ns = ...` instead of globals. Only SavedVariables and slash-command registrations should be global.
- Cache hot globals as locals at the top of the file (`local UnitGUID = UnitGUID`).
- Guard against combat lockdown: never change protected frames while `InCombatLockdown()` is true. Queue the change and apply it on `PLAYER_REGEN_ENABLED`.
- There is no async. Use `C_Timer.After` or `C_Timer.NewTicker` for deferred or repeated work.
- Secret values: never compare, do arithmetic on, branch on, or use as table keys any value that may be secret. Pass it straight to widgets (`StatusBar:SetValue`, `SetTimerDuration`, `Cooldown:SetCooldownFromDurationObject`, `FontString:SetText`). Guard logic with `issecretvalue(v)`.

## Configuration UI
- Every configuration field that accepts typed input (text, number, color, or similar) must have its own explicit confirmation button ("确定"). Reuse the common input helper in `UI/Options.lua`.
- Save and apply a typed value only after the confirmation button is clicked or Enter is pressed. Losing focus must preserve the unconfirmed input without overwriting the saved value. Escape cancels the edit. Validate input before committing it, and retain invalid drafts for correction. Configuration refreshes must not overwrite unconfirmed input.

## Important Files
- `README.md`: user-facing feature overview, installation, configuration, commands, and verification.
- `LICENSE`: Apache 2.0.
- `.gitignore`: Lua template. It ignores `*.zip` and `*.tar.gz`, so packaged release archives are not committed.
- `specs/platform/retail-midnight.md`: baseline Midnight secret-value and PvP API limits, a feasibility matrix, and the "display, don't decide" rules.
- `specs/platform/forever.md`: WoW Forever deltas from the baseline, covering the "First Surname" name identity, 4 battlegrounds and no arena, and API probe status.
- `specs/0001-bg-enemy-frames.md`: enemy panel spec (`NukeBox/`).
- `specs/0002-bg-class-markers.md`: nameplate class marker spec (`NukeBox/UI/Markers.lua`).
- `specs/0003-bg-ally-frames.md`: ally panel spec (`NukeBox/UI/Allies.lua`).
- `NukeBox/Core.lua`: `NukeBoxDB` defaults and all `/nb` subcommands.

## Runtime/Tooling Preferences
- Runtime: the WoW client's embedded Lua 5.1. There is no Node, Bun, or Python toolchain, and none is required.
- No package manager or library-embedding setup (for example `.pkgmeta` or Ace3) is configured.

## Testing & QA
No test framework and no coverage expectations. Verify changes in game with `/reload` and no Lua errors. If you add automated tests later, document the framework, how to run it, and where test files go here.
