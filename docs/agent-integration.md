# CheckThat integration contract for coding agents

This file is for coding agents, not for people. An addon author points an agent at it with one instruction, such as "Bring this addon's CheckThat integration up to date with https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md". The agent then reads the addon's repository, compares it with this contract, and adds or updates everything below that the addon lacks. People should read [Make your addon testable](debug-logging.md) and [Add CheckThat to an existing addon](adopting.md) instead.

Fetch this file fresh each time from the URL above. Its numbers change when CheckThat adds to its contract, and a test in the CheckThat repository fails until this file matches the code.

## Current contract

```ct-integration
doc: 2
checkthat: 1.1.1
api: 4
plan_revision: 4
offline_level: 7
ctx_api: 1
```

| Key | Meaning | Where the addon meets it |
| --- | --- | --- |
| `doc` | Revision of this file's rules. It rises when a rule here changes, even if no number below does. | The stamp (below). |
| `checkthat` | Newest released CheckThat addon and toolkit. | Tools the author installs. |
| `api` | `CheckThat.API_VERSION` in game and in `ct test`. | The bridge file. |
| `plan_revision` | Newest plan format revision. `ct compile` writes `needs:` for it. | `plans/*.yaml`. |
| `offline_level` | Newest `offline.level` of a plan's offline block. | `offline:` blocks. |
| `ctx_api` | `ct.API` in `ct test` files: the `ctx` hook API. | `tests/test_*.lua`. |

## Procedure

Do these steps in order. Stop and ask the author only where a step says so.

1. **Read the stamp.** Look in the addon repository's `AGENTS.md` (or `CLAUDE.md`) for a `## CheckThat` section with the line `CheckThat integration: doc <n>, api <n>, plan <n>, offline <n>, ctx <n>`. No stamp means every number is 0: do a full integration.
2. **Inventory the addon.** Find the TOC files, the debug log (its saved variable, path, format `strings` or `entries`, and buffer cap), every existing `CheckThat` reference, the slash commands (`SLASH_<NAME><n>` globals), `plans/`, `tests/` and any CI file.
3. **Apply each upgrade** in [Upgrades](#upgrades) whose number is above the stamp, oldest first.
4. **Check the invariants** in [Rules](#rules) across the whole integration, not only what you changed.
5. **Run the gate** in [Verify](#verify). Fix every finding. Do not claim success for a command you could not run: say which one and why.
6. **Write the stamp** with the numbers from [Current contract](#current-contract), and the `AGENTS.md` section from [Agent instructions for the addon](#agent-instructions-for-the-addon).
7. **Report** what you added, what you changed, which in-game checks are still owed, and the plan to give a tester (`build/<name>.ct`).

## Rules

These hold at every contract number. A change that breaks one is wrong even when every command passes.

- **CheckThat is optional.** The addon behaves the same for a player without CheckThat. Guard every call: `if CheckThat and CheckThat.Report then ... end`. Test the `missing` and `late` cases (see [Tests](#tests)).
- **Detect features by name, not by number.** Check that the function exists (`CheckThat.Commands`), as in the bridge file. Use `API_VERSION` only for a log line or a test. Never branch on the client's name: check whether a game function exists.
- **One bridge file.** Put every `CheckThat.*` call in one file (`<Addon>/CheckThatBridge.lua`) listed in every TOC. Add `## OptionalDeps: CheckThat` to every TOC.
- **Every call is cheap and never raises.** Each API function returns `true` or `false` (or `nil` for `ActiveRun`) and never raises, so it needs no `pcall`. An addon that wraps its calls in `pcall` anyway, to turn its integration off cleanly, keeps that design. Do not retry on `false`. `Report` returns `false` whenever no run is open: ignore that. For `Entry`, `OnRun` and `Commands`, log a `false` once in the addon's debug log.
- **No personal data.** Log lines, facts and entry results never hold character names, realm names, BattleTags, chat text or guild names. They reach exported results.
- **No input automation.** A plan never clicks, presses keys or runs protected actions for the player. Slash commands in a plan come from the addon's own declared commands. Never add `/run`, `/script`, `/dump` or `/console`.
- **Stable log lines.** Plans match log text. Rewording a checked line is a plan change in the same commit, checked with `ct lines --strict`.
- **Stable step ids.** Never rename, renumber or reuse a step id in a plan. Add new ids.
- **Plan text is not Markdown.** Player-visible plan text uses WoW color codes (`|cff99ccff/my debug on|r`), never backticks or `**`.
- **Unit tests before plans.** Prove logic with `ct test` in the fake client. Keep plan steps for what only the game shows: drawing, protected actions, real server data.
- **Prefer automatic steps.** A step that a log line, a fact or an entry proves is an `auto` step. A player-judged step is for what only eyes on screen can confirm.
- **Keep generated files out of Git.** `build/`, `evidence/` and `.ct.env` are ignored.

## Public API

`CheckThat` is a global table. Every function below is in it from the `api` number in the first column on.

| Since api | Function | Returns | Contract |
| --- | --- | --- | --- |
| 1 | `Report(addon, key, value)` | boolean | Records `[addon] key=value` in `CheckThatDB.global.facts` while a run is open; `false` and nothing recorded otherwise. `addon` 1-32 of `A-Za-z0-9_-`; `key` 1-48 of those and `.`; `value` a boolean, a finite number, or a string up to 120 characters with no control characters. 30 facts per addon per second; 300 kept. Pass numbers as numbers. |
| 2 | `Entry(addon, name, fn)` | boolean | Stores `fn` under `name` (1-42 of `A-Za-z0-9_-.`). A plan step with `call: { addon, entry, args }` calls it once when the step opens, outside combat, and records the fact `[addon] entry.<name>=<result>`. `args` holds at most 8 text, number or boolean values. Return a number, a boolean or short text: the fact keeps 100 characters, and several return values are joined with commas. A throw or a call in combat is recorded as the fact (`threw: ...`, `refused: in combat`), not raised. `ct offline` and `ctx.entry` call it too. |
| 3 | `OnRun(addon, fn)` | boolean | One callback per addon; a later call replaces it. `fn("start", info)` and `fn("end", info)` for the current character's open run of a plan for this addon, in `pcall`. `info`: `plan`, `digest`, `runId`, and on `end` a `reason` of `ended`, `replaced` or `deleted`. A reload sends no `end`; `start` comes again after it, so `start` must be safe twice. `Report` inside `end` records nothing. |
| 3 | `ActiveRun(addon)` | string or nil | The plan title of the current character's open run for this addon, else `nil`. Call it at login to undo test settings left from a run that ended while the addon was off. |
| 4 | `Commands(addon, list)` | boolean | Declares 1-8 slash prefixes (`{ "/my" }`); a later call replaces the list. Each prefix is one word after the slash (letters, digits, `_`). A denied command (`/run`, `/script`, `/dump`, `/console`, `/reload`, the debug tools) or a command CheckThat ships for another known addon makes the whole call `false`. A plan for the addon may then offer these commands as Run buttons. List the same prefixes under the plan's `commands:`. |
| 1 | `API_VERSION` | number | The api number. It only rises, and only when something is added. |

CheckThat also records, with no call from the addon, while a run is open: Lua errors in `CheckThatDB.global.errors` (`<time>.<n> [<addon>] <message>`, 100 kept) and blocked or forbidden actions in `CheckThatDB.global.blocked` (50 kept). A plan reads both as quiet `strings` logs. Full contract: [contracts.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/contracts.md).

## Bridge file

Start from this file. Keep only the parts the addon uses, and keep every guard.

```lua
-- <Addon>/CheckThatBridge.lua: every CheckThat call of this addon. Each is guarded, so the addon works without CheckThat.
local addonName, ns = ...

local function register()
    local CT = CheckThat
    if not CT then return end
    if CT.Commands then CT.Commands(addonName, { "/my" }) end
    if CT.Entry then
        -- major*10000 + minor*100 + patch, for the version step of every plan
        CT.Entry(addonName, "version", function() return ns.VERSION_NUMBER end)
    end
    if CT.OnRun then
        CT.OnRun(addonName, function(event, info)
            if event == "start" then ns.EnterTestMode(info.plan) else ns.LeaveTestMode() end
        end)
    end
    if CT.ActiveRun and not CT.ActiveRun(addonName) then ns.LeaveTestMode() end
end

-- With OptionalDeps, CheckThat loads first. Registering at PLAYER_LOGIN also covers a TOC without it.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", register)

function ns.Fact(key, value)
    if CheckThat and CheckThat.Report then CheckThat.Report(addonName, key, value) end
end
```

- The addon's folder name (`addonName`) is the plan's `addon:` and the name every call uses. It must be 1-32 of `A-Za-z0-9_-`. A name with `.` or `!` gets `false` from every call: tell the author instead of using another name.
- Call `ns.Fact` at the decision point for a typed result that has no log line, or whose number a plan compares (`between`, `ge`).
- `EnterTestMode` and `LeaveTestMode` are the addon's own; add them only when a plan needs test settings. `LeaveTestMode` must be safe when not in test mode.
- Read the version number from the TOC (`C_AddOns.GetAddOnMetadata` or `GetAddOnMetadata`, whichever exists) or keep it beside the TOC version, and test that they match.

## Debug log

A plan proves most steps from the addon's debug log. The addon needs one before a plan can have automatic steps.

- Off by default, with `/<cmd> debug on`, `/<cmd> debug off`, `/<cmd> log` (a copyable window) and `/<cmd> log clear`. Hard failures that turn a feature off are logged even when debug is off.
- A bounded list in saved variables (a few hundred lines), oldest dropped first. Format `strings` (`"[area] text"`) or `entries` (`{ t = <epoch seconds>, msg = "[area] text" }`). Only `entries` supports `within` timing in a sequence.
- One fact per line, written at the decision point, with the values that prove it. Log refusals and skips too: an `absent` check needs a line that proves the code path ran.
- The plan's `logs:` entry names the exact saved variable, path, format and `cap` (the buffer size).

Details and examples: [debug-logging.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/debug-logging.md).

## Plans

A plan is `plans/<addon>.yaml`, compiled with `ct compile` to `build/<addon>.ct`, a `!CT1!` string the tester imports with `/ct import`.

- Write and revise plans with the `ct-test-plan` skill when it is installed ([skills.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/skills.md)); read finished runs with `ct-verify`. Without the skills, follow [authoring-plans.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/authoring-plans.md) and validate with the format in [test-plan.schema.json](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/schema/test-plan.schema.json).
- **First step: the version check.** With a `version` entry, an `auto` step that calls it and checks the fact. `value` is the version under test as `major*10000 + minor*100 + patch` (1.2.3 is 10203):
  ```yaml
  - id: my.version
    title: Check the MyAddon version
    action: { kind: manual, text: Nothing to do. CheckThat reads the version. }
    expect: the version is the one under test.
    auto: true
    call: { addon: MyAddon, entry: version }
    verify: [assertions]
    assertions:
    - { kind: fact, source: facts, addon: MyAddon, key: entry.version, op: ge, value: 10203 }
  ```
  Without a `version` entry, a player step that reads the version in the AddOns list.
- **Last step: no Lua errors.** A step that checks the quiet `errors` source with `scope: run`, `absent: true` and `pattern: "%[<Addon>%]"`. As an `auto` step it needs a `timeout`, because an absence is judged at the end; a step the player judges needs none:
  ```yaml
  - id: my.errors
    title: No Lua errors
    action: { kind: manual, text: Nothing to do. CheckThat checks the errors of this run. }
    expect: no Lua error from MyAddon.
    auto: true
    timeout: 5
    verify: [assertions]
    assertions:
    - { kind: log, source: errors, pattern: "%[MyAddon%]", absent: true, scope: run }
  ```
- Log sources for CheckThat's own lists:
  ```yaml
  logs:
    facts: { global: CheckThatDB, path: global.facts, format: strings, cap: 300 }
    errors: { global: CheckThatDB, path: global.errors, format: strings, quiet: true, cap: 100 }
    blocked: { global: CheckThatDB, path: global.blocked, format: strings, quiet: true, cap: 50 }
  ```
- Leave `needs:` out of the YAML; `ct compile` writes it from the keys the plan uses.
- Keep a plan short: about 25 steps, 10 a section. Split large addons into a foundation plan and feature plans.

## Tests

`ct test <AddonFolder> --tests tests` runs `tests/test_*.lua` in a fake Era and Forever client. Each test file starts with `local ct = ...`. Reference: [addon-tests.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/addon-tests.md).

Cover the integration itself with these tests, and keep them passing:

```lua
local ct = ...
ct.test("the version entry answers", function(ctx)
    ctx.ok(type(ctx.entry("version")) == "number", "entry.version is a number")
end)
ct.test("a fact is recorded only during a run", function(ctx)
    -- trigger the behavior once with no run open, then:
    ctx.eq(#ctx.reports(), 0, "no fact before the run")
    ctx.run("start", { plan = "Test plan" })
    -- trigger the behavior that reports a fact, then:
    ctx.ok(#ctx.reports() > 0, "fact recorded")
    ctx.run("end")
end)
ct.test("works when CheckThat loads late", { checkThat = "late" }, function(ctx)
    -- the same behavior as above, with no error
end)
ct.test("works without CheckThat", { checkThat = "missing" }, function(ctx)
    -- the same behavior as above, with no error
end)
```

Add an `offline:` block to a plan only when the plan's steps need the fake client to replay addon code (`ct offline`). New blocks declare `level: 7`, the `offline_level` above. Reference: [offline-and-recordings.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/offline-and-recordings.md).

## Verify

Run each command that applies, from the addon repository root, and fix every finding:

```sh
ct test <AddonFolder> --tests tests
ct validate plans/<addon>.yaml --addon-src <AddonFolder>
ct lines plans/<addon>.yaml --addon-src <AddonFolder> --strict
ct replay-flow plans/<addon>.yaml
ct offline plans/<addon>.yaml --addons . --client both    # only for a plan with an offline: block
ct compile plans/<addon>.yaml -o build/<addon>.ct
```

`ct` comes from the toolkit or plugin install ([setup.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/setup.md)). `ct doctor` shows the Python and LuaJIT it finds. Never point the addon's scripts or CI at a local CheckThat checkout. CI may clone CheckThat at a pinned commit or tag; raise the pin when the contract changes. In CI, run the same commands; see [adopting.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/adopting.md) for the job layout.

Done means: every command above passes, the TOCs list `## OptionalDeps: CheckThat` and the bridge file, the stamp matches [Current contract](#current-contract), and the report names each in-game check still owed.

## Upgrades

Apply each row whose number is above the addon's stamp. A row never asks to remove or rename what an earlier row added.

| Upgrade | What to add |
| --- | --- |
| doc 1 | The stamp, the `AGENTS.md` section, the bridge file, the four integration tests, the version step first and the no-Lua-error step last in every plan. |
| doc 2 | Nothing to add. `pcall` around CheckThat calls and a CI clone of CheckThat at a pinned commit are allowed: keep them where the addon has them. |
| api 1 | `Report` for typed results; a `facts` log source in plans that check them. |
| api 2 | A `version` entry and any entry a plan `call:` needs. Register entries at `PLAYER_LOGIN`. |
| api 3 | `OnRun` and `ActiveRun` when the addon has test settings a plan needs; a login cleanup with `ActiveRun`. |
| api 4 | `Commands` with the addon's slash prefixes, and the same list in each plan's `commands:`. |
| plan 1 | A plan per addon under `plans/`, compiled to `build/`. |
| plan 2 | `commands:` in each plan, so steps get Run buttons. |
| plan 3 | Use `within` for timing in a sequence on an `entries` log, and the `money`, `bag-free-slots`, `item-count` and `frame-text` state probes in place of player steps that read those values. |
| plan 4 | Use the `bind-location` and `in-combat` probes, `call:` on a step the player judges when an entry proves part of it, and `capture` to carry a value from one step to a later one. |
| offline 1-7 | New offline blocks declare the current level. Raise an existing block's level only when its tests still pass at the new level: each level checks more (see the level table in offline-and-recordings.md). |
| ctx 1 | `ct test` files that use `ctx` as documented in addon-tests.md. |

## Agent instructions for the addon

Write this section into the addon repository's `AGENTS.md` (create the file if needed; keep `CLAUDE.md` pointing at it). Replace the placeholders, and keep the stamp line exact so the next run of this procedure can read it.

```markdown
## CheckThat

CheckThat integration: doc <doc>, api <api>, plan <plan_revision>, offline <offline_level>, ctx <ctx_api>

To update the integration, follow https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md.

- All CheckThat calls live in <Addon>/CheckThatBridge.lua and are guarded; the addon works without CheckThat.
- plans/<addon>.yaml is the plan of record. Update it in the same change as any log line, fact or entry it checks. Never rename a step id.
- Before handing a plan to a tester, run: ct test <AddonFolder> --tests tests; ct validate, ct lines --strict, ct replay-flow and ct compile on each plan.
```
