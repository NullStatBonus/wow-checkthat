# Test your addon's Lua

`ct test` runs Lua unit tests for your addon in a fake WoW Classic client—without opening the game. You get each client's measured functions, enums, events, load order, saved variables, combat lockdown, dialogs, chat, tooltips, virtual clock, the nil-read report, and a report of the game calls that answered nothing ([Answered-nothing report](offline-and-recordings.md#answered-nothing-report)). Each test gets a fresh load of your addon on every client your TOC files target.

`ct test` needs LuaJIT (`ct doctor --tools` checks your setup; see [Set up the tools](setup.md)). For copy-pasteable patterns (Era vs. Forever API splits, async item loads, combat drivers, character switching, chat filters, and CTProbe recordings), see the [Testing cookbook](recipes.md).

Pass the folder that holds your addon's `.toc` files:

```sh
ct test HelloCT
```

If you keep test files outside the folder you ship, pass `--tests DIR`:

```sh
ct test MyAddon --tests tests
```

Run `ct test` with no folder argument when you are already inside the addon folder.

## Quick example

The CheckThat toolkit ships a 30-line starter addon in `examples/HelloCT`. It counts `BAG_UPDATE` events, saves the count in `HelloCTDB`, reports facts on `/hello`, and registers a `count` entry:

```lua
-- HelloCT/Core.lua
local name, ns = ...

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == name then
        HelloCTDB = HelloCTDB or { bags = 0 }
        frame:RegisterEvent("BAG_UPDATE")
    elseif event == "BAG_UPDATE" then
        HelloCTDB.bags = HelloCTDB.bags + 1
    end
end)

SLASH_HELLOCT1 = "/hello"
SlashCmdList["HELLOCT"] = function()
    local count = HelloCTDB and HelloCTDB.bags or 0
    print("HelloCT: " .. count .. " bag updates")
    if CheckThat and CheckThat.Report then
        CheckThat.Report("HelloCT", "version", 100)
        CheckThat.Report("HelloCT", "bags", count)
    end
end

if CheckThat and CheckThat.Entry then
    CheckThat.Entry(name, "count", function() return HelloCTDB and HelloCTDB.bags or 0 end)
end
```

Its test file lives in `HelloCT/tests/test_bags.lua`:

```lua
-- HelloCT/tests/test_bags.lua
local ct = ...

ct.test("a bag update is counted", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(HelloCTDB.bags, 1, "bag updates")
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(HelloCTDB.bags, 2, "bag updates after a second one")
end)

ct.test("/hello reports the count to CheckThat during a run", function(ctx)
    ctx.run("start", { plan = "Hello" })
    ctx.fire("BAG_UPDATE", 0)
    SlashCmdList["HELLOCT"]()
    ctx.same(ctx.reports(), { "[HelloCT] version=100", "[HelloCT] bags=1" }, "facts")
end)
```

From the folder that holds `HelloCT/`, run `ct test HelloCT`. Because `HelloCT` ships TOC files for both Classic Era (`HelloCT_Vanilla.toc`) and WoW Forever (`HelloCT_Camelot.toc`), both tests run on each client:

```text
ok    era      tests/test_bags.lua  a bag update is counted
ok    era      tests/test_bags.lua  /hello reports the count to CheckThat during a run
ok    forever  tests/test_bags.lua  a bag update is counted
ok    forever  tests/test_bags.lua  /hello reports the count to CheckThat during a run
era: Globals read as nil in this run (interface 11509):
  HelloCTDB
forever: Globals read as nil in this run (interface 16001):
  HelloCTDB
test: 4 passed, 0 failed
```

Seeing `HelloCTDB` in `Globals read as nil in this run` is normal on a fresh load—the saved variable starts as `nil` until your addon initializes it.

## Write tests

Put test files in `<addon>/tests/` (or the folder you pass to `--tests`) named `test_<name>.lua` or `<name>_test.lua`.

- Only files that contain the word `ct.test` run, so files written for another test runner can sit in the same folder and are skipped cleanly.
- If a file registers tests through a helper function, include `ct.test` in a comment so `ct test` picks it up.
- Each file receives `ct` as `...` and registers tests with `ct.test(name, fn)` or `ct.test(name, options, fn)`.
- Each test function receives `ctx` (the same object available in a plan's [Lua hooks](offline-and-recordings.md#lua-hooks)). `ctx.ns` is your addon's private namespace (the second value of `...` in your addon files).
- A test passes when its function returns, and fails with the error text when it raises an error or when your addon fails to load.

### Test options: saved variables, mocks, combat, and clients

The optional second argument to `ct.test` accepts `savedVariables`, `mocks`, `clients`, `checkThat`, `uncachedItems`, `character`, `perCharacter`, and `level`:

```lua
local ct = ...

ct.test("bag count survives a reload", {
    savedVariables = { HelloCTDB = { bags = 5 } },
}, function(ctx)
    ctx.reload()
    ctx.eq(HelloCTDB.bags, 5, "bags after reload")
end)

ct.test("money comes from a mock", {
    mocks = { GetMoney = { returns = { 12345 } } },
}, function(ctx)
    ctx.eq(GetMoney(), 12345, "mocked copper")
end)

ct.test("combat lockdown toggles", function(ctx)
    ctx.eq(InCombatLockdown(), false, "out of combat")
    ctx.combat(true)
    ctx.eq(InCombatLockdown(), true, "in combat")
end)
```

- **`savedVariables` and `mocks`** use the same shape as an offline block ([Offline plan checks and recordings](offline-and-recordings.md)). Mocks are installed before your addon loads. A `{ recording = "..." }` mock reads bundled recordings plus your own folder when you pass `--recordings DIR`. To change a mock's answers while the test runs, call `ctx.mock` ([The `ctx` reference](#the-ctx-reference)).
- **`uncachedItems`, `character`, and `perCharacter`** declare item IDs that start without cached data, who logs in first, and other characters' `SavedVariablesPerCharacter` values keyed `Name-Realm`:

```lua
ct.test("each character keeps its own list", {
    savedVariables = { MyAddonDB = { shared = 1 }, MyAddonCharDB = { who = "main" } },
    perCharacter = { ["Alt-Realm"] = { MyAddonCharDB = { who = "alt" } } },
}, function(ctx)
    MyAddonDB.shared = 2
    ctx.reload({ character = { name = "Alt" } })
    ctx.eq(UnitName("player"), "Alt", "logged in as the alt")
    ctx.eq(MyAddonCharDB.who, "alt", "the alt's own list")
    ctx.eq(MyAddonDB.shared, 2, "account data carried over")
end)
```

- **`clients`** restricts a test to specific clients (for example `clients = { "forever" }`). On other clients the test is left out silently. If every test is left out on all running clients, `ct test` exits `2`.
- **`ct.client` and `ct.interface`** tell you which client (`"era"` or `"forever"`) and TOC interface number the file is running against. Read them at file scope when mocks or recordings differ by client—mocking a function that the running client does not have fails the load:

```lua
local ct = ...
local money = ct.client == "forever" and "merchant:GetMoney()" or "gear:GetMoney()"

ct.test("money comes from a recording", {
    mocks = { GetMoney = { { recording = money } } },
}, function(ctx)
    ctx.ok(GetMoney() > 0, "recorded money")
end)

ct.test("Forever uses C_Item.GetItemInfo", { clients = { "forever" } }, function(ctx)
    ctx.ok(C_Item and C_Item.GetItemInfo, "C_Item.GetItemInfo exists")
end)
```

- **`level`** keeps a test at an older offline level (7 to the newest). `ct test` runs the newest level (9), whose default answers, typed defaults for documented functions, dependencies and XML frames can change what a test sees; a test written for level 7 or 8 answers keeps `{ level = 7 }` or `{ level = 8 }` until you update it ([Older offline levels](offline-and-recordings.md#older-offline-levels)).

## Test your CheckThat integration

Inside `ct test`, your addon gets CheckThat's public global `CheckThat` with the same rules as in WoW (`API_VERSION` 4, `Entry`, `OnRun`, `ActiveRun`, `Commands`, and `Report`). `Report` records only while a run is open, just like in game.

Use `ctx.run`, `ctx.entry`, and `ctx.reports` to test how your addon integrates with CheckThat:

```lua
local ct = ...

ct.test("the count entry returns bag updates", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(ctx.entry("count"), 1, "entry.count")
end)

ct.test("run lifecycle activates and clears ActiveRun", function(ctx)
    ctx.run("start", { plan = "Hello" })
    ctx.eq(CheckThat.ActiveRun("HelloCT"), "Hello", "ActiveRun during run")
    ctx.run("end")
    ctx.eq(CheckThat.ActiveRun("HelloCT"), nil, "ActiveRun after end")
end)

ct.test("addon works when CheckThat loads late", { checkThat = "late" }, function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(HelloCTDB.bags, 1, "bag count still works")
end)

ct.test("addon works without CheckThat installed", { checkThat = "missing" }, function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    SlashCmdList["HELLOCT"]()
    ctx.eq(HelloCTDB.bags, 1, "bag count without CheckThat")
end)
```

`checkThat` controls when the global `CheckThat` appears:

- **`"early"` (default):** CheckThat loads before your addon, so `CheckThat` exists when your first file runs. WoW does this when your TOC lists `## OptionalDeps: CheckThat` (or `## Dependencies: CheckThat`), or when your addon's name sorts after `CheckThat`.
- **`"late"`:** CheckThat loads after your addon. `CheckThat` is `nil` while your files run and during your `ADDON_LOADED` handler. Then `ADDON_LOADED` fires for `"CheckThat"` before `VARIABLES_LOADED`, and `CheckThat` becomes available afterward. In game, a frame your addon created before Ace3 loads still reads `CheckThat` as `nil` inside its own `ADDON_LOADED("CheckThat")` handler; register your integration at `PLAYER_LOGIN` if you want it to work without `OptionalDeps`.
- **`"missing"`:** `CheckThat` is `nil` for the entire test, matching a player who does not have CheckThat installed.
- **`state = { ... }`:** Level 9. The character the fake client starts with, as `ctx.character` takes it. It is set again on every reload.
- **`{ api = n }`:** CheckThat loads early, as an older CheckThat would: only the functions of API levels 1 to `n` are there (`Report` 1, `Entry` 2, `OnRun` and `ActiveRun` 3, `Commands` 4), and `API_VERSION` is `n`. Use it to test the guard for a function a tester's CheckThat may lack, such as `{ api = 3 }` for an addon that calls `CheckThat.Commands`. `n` above CheckThat's own `API_VERSION` fails the test.

`CheckThat` is omitted from the nil-read report because the test chooses whether it is present.

## Run `ct test`

```sh
ct test [folder] [--client era|forever|both] [--name TEXT] [--recordings DIR] [--tests DIR]
```

Options:

- **`folder`** — Path to the addon folder holding your `.toc` files. Defaults to the current folder (`.`).
- **`--tests DIR`** — Run `test_*.lua` and `*_test.lua` files from `DIR` instead of `<folder>/tests/`. Use this when your repository keeps tests outside the shipped addon folder (for example `ct test MyAddon --tests tests`). Files in `DIR` that do not name `ct.test` are skipped; a file that names `ct.test` but registers no test fails.
- **`--client era|forever|both`** — Run one client only. Defaults to `both` (every client your folder has a TOC for).
- **`--name TEXT`** — Run only tests whose name contains `TEXT`.
- **`--recordings DIR`** — Add your own recordings folder created with `ct recordings -o` ([Record your own calls](offline-and-recordings.md#record-your-own-calls)).

Exit codes:

- **`0`** — Every test passed.
- **`1`** — One or more tests failed, or a test file had a load or runtime error.
- **`2`** — `ct test` could not start: no Classic Era or Forever TOC found, TOC files do not share an addon name, no matching test file calls `ct.test`, no TOC for the requested `--client`, no test matches `--name`, or every test was excluded by `clients`.

## The `ctx` reference

`ctx` is a public, stable API shared by `ct test` and offline plan [Lua hooks](offline-and-recordings.md#lua-hooks). Future releases only add fields and never remove or change existing ones. A plan hook can use every field except `ctx.run`.

| Field | What it does |
| --- | --- |
| `ctx.ns` | Your addon's private namespace (the second value of `...` in its files) for the current load. `ctx.reload()` or a new offline group creates a new table. |
| `ctx.client`, `ctx.level` | The running client (`"era"` or `"forever"`) and offline level (`7` in `ct test`). |
| `ctx.fire(event, ...)` | Fires an event at frames your addon created that registered it. Returns how many handlers ran. Raises if a handler raises, if the client lacks the event, or if the arguments do not match the event's payload. |
| `ctx.combat(on)` | Enters (`true`) or leaves (`false`) combat. Entering fires `PLAYER_REGEN_DISABLED`, then sets `InCombatLockdown()` to `true`; leaving sets it `false`, then fires `PLAYER_REGEN_ENABLED`. State drivers (`[combat] hide`) update right after the event in the same call. No event fires when the state does not change. |
| `ctx.advance(seconds)` | Moves the virtual clock in 1/32-second frames, running due `C_Timer` callbacks and visible `OnUpdate` scripts. Returns how many timers ran; raises when a timer or `OnUpdate` raises. |
| `ctx.mockCalls(api)` | Number of times the mock for `api` has been called in this test or group. |
| `ctx.mock(api, answers)` | Replaces or adds a mock for `api` from the next call (for example `ctx.mock("GetMoney", { returns = { 990000 } })`). Accepts a single rule, a list of rules, or `{ recording = "..." }`. Keeps existing call counts and updates file-scope local captures; survives `ctx.reload()`. Raises for disallowed or missing client functions. |
| `ctx.said()` | Lines added to chat so far, in order, with color codes kept: `print`, `DEFAULT_CHAT_FRAME:AddMessage`, and `CHAT_MSG_` events your message filters let through. Returns a copy. |
| `ctx.slash(line)` | Runs a slash command (such as `ctx.slash("/hello  count")`) like the chat box: matches `SLASH_<NAME><n>` case-insensitively and passes the trimmed remainder (`"count"`) and `ChatFrame1EditBox` to the handler as addon code. Raises if no addon owns the command or the handler raises. |
| `ctx.character(state)` | Level 9: fills the character the fake client answers from, and fires the events of each area it changes at your addon's frames (only events the client has). `state` is a table; each area it names replaces that area, `false` clears one, `reset = true` clears all first. Areas: `player` (`health`, `maxHealth`, `power`, `level`, `dead`), `equipment` (`[slot 0-19] = id or { id, count, quality, durability, maxDurability, texture, link }`), `bags` (`[bag] = { size, slots = { [n] = item } }`; the backpack is bag 0 with 16 slots, the bank bag -1), `auras` (`[unit] = { { name, spellId, count, duration, expires, harmful, dispelName, source } }`), `quests` (`{ id, title, level, header, objectives = { { text, have, need, done } }, watched }`, `completed = { ids }`), `spellbook` (`{ tabs = { { name, spells = { id } } } }`), `known`, `talents`, `actionbars` (`[slot] = { type, id }`), `group` (`{ type = "party" or "raid", members = { { name, class, role, level, health, leader, assist, subgroup } } }`), `target`, `focus`, `mouseover`, `pet`, `targettarget` (`{ name, level, health, maxHealth, hostile, class, npcID }`), `money`, `rest`, `instance`, `stats`, `reputation`, `skills`, `professions`, `tradeskill`, `mail`, `guild`, `currencies`, `cooldowns` (`spells`, `items`, `actions`, `inventory`, each `{ start, duration }` or `{ duration, remaining }`), `cursor`, `active`, `merchant` (`canRepair`, `tradeskillTrainer`), `loot` (a list of items or `{ money = copper }`), `screen` (`width`, `height`, `uiScale`, `framerate`), `location` (`mapID`, `zone`, `subzone`, `minimapZone`, `x`, `y`, `facing`, `taxi`), `input` (`buttons = { "LeftButton" }`, `pointer = { x, y }` in pixels; the mouse focus is the topmost mouse-enabled frame under it) and `markers` (`{ target = 8 }`). The `player` area also takes `xp`, `xpMax`, `maxLevel`, `season`, `form` and `forms`. With no argument it returns a copy of the state. The state stays across `ctx.reload` and starts from the `state` option of `ct.test`. Item names come from the harvest and read `Item 12345` for an id it lacks (unmeasured). A bad area or value raises with its name. |
| `ctx.state(state)` | Level 9: fills the state of the other `C_*` functions the same way `ctx.character` fills the character, and fires the events of each area it changes at your addon's frames. Areas: `gameRules` (`[Enum.GameRule.X] = true or a number`), `specGroup`, `numSpecGroups`, `warMode`, `petBattle`, `challengeMode`, `friends` (`{ guid, name, connected }`), `gossip` (`options`, `activeQuests`, `availableQuests`), `mounts`, `equipmentSets`, `lossOfControl`, `lootHistory`, `engravings`, `keystone`, `challenge`, `azerite`, `scenario`, `bnet`, `areas`, `mapGroups`, `tracking`, `toyBox`, `restrictions`, `secrets`, `flags`, `overlays`, `summons`, `petSpells`, `zonePvP`, `editMode`. `false` clears an area. An unknown area raises and changes nothing. No value returns the live state, which also keeps what calls did (`used`, `whispers`, `invites`, `selected`). It stays across `ctx.reload`. `docs/contracts.md` lists each area's shape. |