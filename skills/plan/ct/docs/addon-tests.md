# Test your addon's Lua

`ct test` runs Lua unit tests for your addon in the fake WoW client—without opening the game. You get each client's real functions and events, load order, saved variables, combat lockdown, a virtual clock, and the nil-read report. Each test gets a fresh load of your addon on every client your TOC files target.

`ct test` needs LuaJIT (`ct doctor --tools` checks your setup; see [Set up the tools](setup.md)).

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
- Each test function receives `ctx` (the same object available in a plan's [Lua hooks](authoring-plans.md#lua-hooks)). `ctx.ns` is your addon's private namespace (the second value of `...` in your addon files).
- A test passes when its function returns, and fails with the error text when it raises an error or when your addon fails to load.

### Test options: saved variables, mocks, combat, and clients

The optional second argument to `ct.test` accepts `savedVariables`, `mocks`, `clients`, `checkThat`, `uncachedItems`, `character`, and `perCharacter`:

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

- **`savedVariables` and `mocks`** use the same shape as an offline block ([Check addon code offline](authoring-plans.md#check-addon-code-offline)). Mocks are installed before your addon loads. A `{ recording = "..." }` mock reads bundled recordings plus your own folder when you pass `--recordings DIR`. To change a mock's answers while the test runs, call `ctx.mock` ([The `ctx` reference](#the-ctx-reference)).
- **`uncachedItems`, `character` and `perCharacter`** use the same shape as an offline block ([Item data, characters and per-character saved variables](authoring-plans.md#check-addon-code-offline)): item ids that start with no item data, who logs in first, and the `SavedVariablesPerCharacter` values of other characters, keyed `Name-Realm`:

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
- **`"late"`:** CheckThat loads after your addon. `CheckThat` is `nil` while your files run and during your `ADDON_LOADED` handler. Then `ADDON_LOADED` fires for `"CheckThat"` before `VARIABLES_LOADED`, and `CheckThat` becomes available afterward. In game, a frame your addon made reads `CheckThat` as nil even in its own `ADDON_LOADED("CheckThat")` handler, unless another addon embedding Ace3 loaded before yours (measured on both clients, #286). Register your integration at `PLAYER_LOGIN` if you want it to work even without `OptionalDeps`.
- **`"missing"`:** `CheckThat` is `nil` for the entire test, matching a player who does not have CheckThat installed.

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
- **`--recordings DIR`** — Add your own recordings folder created with `ct recordings -o` ([Record your own calls](authoring-plans.md#record-your-own-calls)).

Exit codes:

- **`0`** — Every test passed.
- **`1`** — One or more tests failed, or a test file had a load or runtime error.
- **`2`** — `ct test` could not start: no Classic Era or Forever TOC found, TOC files do not share an addon name, no matching test file calls `ct.test`, no TOC for the requested `--client`, no test matches `--name`, or every test was excluded by `clients`.

## The `ctx` reference

`ctx` is a public, stable API shared by `ct test` and offline plan [Lua hooks](authoring-plans.md#lua-hooks). Future releases only add fields and never remove or change existing ones. A plan hook can use every field except `ctx.run`.

| Field | What it does |
| --- | --- |
| `ctx.ns` | Your addon's private namespace (the second value of `...` in its files) for the current load. `ctx.reload()` or a new offline group creates a new table. |
| `ctx.client`, `ctx.level` | The running client (`"era"` or `"forever"`) and offline level. |
| `ctx.fire(event, ...)` | Fires an event at frames that registered it. Returns how many handlers ran. Raises if a handler raises, if the client lacks the event, or if the arguments do not match the event's payload. |
| `ctx.combat(on)` | Enters (`true`) or leaves (`false`) combat, as the fake client models it. At level 7 entering fires PLAYER_REGEN_DISABLED, then `InCombatLockdown()` turns true; leaving turns it false, then fires PLAYER_REGEN_ENABLED. State drivers such as `[combat] hide` update right after the event, in the same call. No event fires when the state does not change. Raises when a handler raises, after the state changed. |
| `ctx.advance(seconds)` | Moves the clock and runs the timers that come due. At level 7 it also runs `OnUpdate` once a frame ([What the fake client models](#what-the-fake-client-models)). Returns how many timers ran; raises when a timer or an `OnUpdate` script raises. |
| `ctx.mockCalls(api)` | Number of times the mock for `api` has been called in this test or group. |
| `ctx.mock(api, answers)` | Replaces the answers of the mock for `api` from the next call, such as `ctx.mock("GetMoney", { returns = { 990000 } })` after a purchase. `answers` has the shape of one `mocks` entry: a rule, a list of rules, or `{ recording = "..." }`. The allow list is the same. A function already mocked keeps its call count, and an addon that captured it in a local sees the new answers. A function not mocked before is mocked from now on. The new answers stay for the rest of the test, also after `ctx.reload()`. Raises for a function off the allow list, one the client lacks, or another shape. |
| `ctx.said()` | Level 7. The lines added to the chat so far, in order, with color codes kept: `print`, `DEFAULT_CHAT_FRAME:AddMessage`, and the `CHAT_MSG_` events your message filters let through. Returns a copy. |
| `ctx.slash(line)` | Level 7. Types a slash command, such as `ctx.slash("/hello  count")`, as the chat box does: the command matches a `SLASH_<NAME><n>` global in any case, and the handler gets the rest of the line trimmed (`"count"`) and `ChatFrame1EditBox`. It runs as addon code. Raises when no addon owns the command or the handler raises. Chat types (`/s`), emotes and Blizzard's own commands are not modeled. |
| `ctx.sent()` | Level 7. The `SendChatMessage` and `C_ChatInfo.SendChatMessage` calls so far, each `{ message, chatType, language, target }`. Nothing is sent, so no chat event comes back. |
| `ctx.modifier(key, down)` | Level 7. Presses (`true`) or lets go (`false`) `"shift"`, `"ctrl"` or `"alt"`: `IsShiftKeyDown` and the others answer it, `MODIFIER_STATE_CHANGED` fires (`"LSHIFT"`, `1` or `0`), and state drivers update right after it, in the same call. |
| `ctx.eq(got, want, what)` | Raises `what: expected want, got got` when `got ~= want`. The error starts with your test file and line number. |
| `ctx.same(got, want, what)` | Deep-compares tables (including cyclic tables) and raises with the first differing path, such as `t.a.b: expected 2, got 1`. |
| `ctx.ok(value, what)` | Raises `what: expected a true value, got value` when `value` is `false` or `nil`. |
| `ctx.raises(fn, text, what)` | Calls `fn` and raises unless `fn` raises an error containing plain `text` (or any error when `text` is `nil`). Returns the error string. |
| `ctx.reload(options)` | Simulates `/reload`: fires logout events, serializes saved variables, and reloads your addon fresh. `ctx.ns` points to the new namespace afterward. Raises if a handler raises. At level 7, `ctx.reload({ character = { name = "Alt", realm = "Realm" } })` logs in as another character: account saved variables carry over, per-character ones are kept for the old character and come from the new one's store (`perCharacter`, or nothing). The realm defaults to the current one. |
| `ctx.entry(name, ...)` | Calls an entry your addon registered under its own name with `CheckThat.Entry`, running as addon code, and returns its values. Returns `nil` when no such entry exists. Raises if the entry raises or during combat. |
| `ctx.reports()` | Returns a list of `[addon] key=value` strings recorded by `CheckThat.Report` in the current load. |
| `ctx.run(event, info)` | `ct test` only. `"start"` opens a run of a plan for your addon; `"end"` ends it, firing your `CheckThat.OnRun` callback, updating `CheckThat.ActiveRun`, and turning `CheckThat.Report` on or off. `info` may set `plan` (default `"Test plan"`), `digest`, `runId`, `addon` (default yours), and `reason` for `"end"` (`"ended"`, `"replaced"`, or `"deleted"`). Starting a run while one is open ends the first with `"replaced"`. An open run survives `ctx.reload()`, firing `"start"` again when your addon registers. Raises if `OnRun` raises, if `"end"` is called with no open run, or if called from an offline plan hook. |

## What the fake client models

`ct test` runs at the newest offline level (7). Your addon's code sees what it sees in game:

- **Frames and events.** Frame getters return real values (`GetName`, `GetParent`, `GetAttribute`, `GetScript`, `GetAlpha`, `GetID`, `GetChecked`, `GetValue`, `IsVisible`, `IsProtected`). `UnregisterAllEvents`, `RegisterAllEvents` and `IsEventRegistered` work (as in the game, `IsEventRegistered` is false for an event the frame gets only through `RegisterAllEvents`), and `HookScript("OnEvent")` hooks run after the handler. `Click()` runs `OnClick` also on a hidden button. A new font string's `GetText` is nil.
- **Clock and combat.** `ctx.advance` moves the clock in frames of 1/32 second: the timers due run first, then `OnUpdate` of every visible frame, so `ctx.advance(1)` is 32 frames. `ctx.combat(true)` fires `PLAYER_REGEN_DISABLED` before `InCombatLockdown()` turns true, and `ctx.combat(false)` fires `PLAYER_REGEN_ENABLED` after it turns false. `GetTimePreciseSec`, `debugprofilestop` and `date` follow the virtual clock; `date` reads it in UTC.
- **Blizzard's Lua helpers.** `wipe`, `strsplit`, `strtrim`, `strjoin`, `CopyTable`, `tContains`, `tInvert`, `Clamp`, `Round`, `GenerateClosure`, `CreateColor` and the others work as Blizzard's source and the wiki say. `securecall` calls the function; an error goes to the error handler, and the fake client's own handler raises it again, so the test fails with it.
- **Measured game data.** Each client's values and text (`WOW_PROJECT_ID`, `ERR_NOT_IN_COMBAT`), every enum (`Enum.GameRule.RPRuleset` is 214 on Forever and nil on Era), tables such as `SOUNDKIT` and `RAID_CLASS_COLORS`, and named frames such as `Minimap` and `ChatFrame1`, as the census measured them. A function inside such a table, and `C_GameRules.IsGameRuleActive`, returns nothing unless your test mocks it. The text is the English client's.
- **Dialogs.** `StaticPopup_Show(which, text1, text2, data)` returns the frame `StaticPopup1` to `StaticPopup4` with `which`, `data` and its text, runs `OnShow`, and returns nil with all four in use (after `OnCancel(nil, data)`). `StaticPopup1Button1:Click()` runs `OnAccept(self, data, data2)` and `StaticPopup1Button2:Click()` runs `OnCancel(self, data, "clicked")`; the dialog hides unless the handler returns true. `StaticPopup_Hide`, `StaticPopup_FindVisible`, `StaticPopup_Visible` and `StaticPopup_EscapePressed` (`hideOnEscape`; `OnEscape` on Forever) work, `exclusive` and reuse of the same `which` cancel with `"override"`, and a `timeout` runs out on the virtual clock with `"timeout"`. Dialogs are not protected, so they show and answer in combat. A dialog has `GetButton1` to `GetButton4`, `GetButton`, `GetButtons`, `GetEditBox` (`StaticPopup1EditBox`; only its text is kept, and it is cleared when the dialog hides), `GetEditBoxText` and `GetTextFontString`, and on Forever `GetExtraButton`.
- **Chat and slash commands.** `DEFAULT_CHAT_FRAME` is `ChatFrame1`; `print` goes through it, so a hook on its `AddMessage` sees `print` output. `ChatFrame1` registers the `CHAT_MSG_` events it gets in game with the default chat tabs (48 on Era, 57 on Forever, never `CHAT_MSG_ADDON`; `IsEventRegistered`, `UnregisterEvent` and `UnregisterAllEvents` work on it), gets the ones you fire before your frames do, and runs the message filters (`ChatFrame_AddMessageEventFilter`): a filter that returns true hides the message, one that returns `false, newText, ...` changes it. The line it adds is the one Blizzard's chat code builds: a `CHAT_MSG_SYSTEM` or loot message as it is, a `CHAT_MSG_SAY` from `Bob-Realm` as `|Hplayer:Bob-Realm:<lineID>:SAY:|h[Bob]|h says: hello`, with the AFK or DND flag, the channel in front and the realm left out as the game does. It has no class colour, language tag or timestamp. Read the chat with `ctx.said()`, type a command with `ctx.slash`, and read `SendChatMessage` calls with `ctx.sent()`.
- **Attributes and state drivers.** `SetAttribute` runs `OnAttributeChanged(self, name, value)` on every call, with the name in lower case (attribute names ignore case). `RegisterStateDriver`, `RegisterAttributeDriver`, `UnregisterStateDriver` and `UnregisterAttributeDriver` read `[combat]`, `[nocombat]`, `[mod]`, `[mod:shift/ctrl]`, the side forms such as `[mod:lshift]` and `[mod:rctrl]`, and `[nomod]`; any other conditional is false. `ctx.modifier` presses the left key, so `[mod:rshift]` and `IsRightShiftKeyDown()` stay false. As in the game, a driver resolves when it is registered, every 0.2 seconds, and right after a combat or modifier change: `ctx.combat` and `ctx.modifier` apply it after the event handlers, in the same call. A `visibility` driver shows or hides the frame and sets `statehidden`; another state sets `state-<name>`. Secure handlers (`SecureHandlerWrapScript`) and the restricted environment are not modeled.
- **Tooltip text.** A named tooltip, `GameTooltip` or your own `CreateFrame("GameTooltip", "MyScanTip", UIParent, "GameTooltipTemplate")`, fills `<name>TextLeftN` and `<name>TextRightN` as lines are added: `GetText`, `GetTextColor` and `IsShown` answer. A line without a color reads the client's `NORMAL_FONT_COLOR`. `NumLines` counts them, `ClearLines` and `Hide` clear them (`GetText` then reads nil), `SetText` and an item `SetHyperlink` show the tooltip, and `GetItem` answers the item's own name and link after `SetItemByID` or `SetHyperlink`. `OnTooltipCleared` runs when `ClearLines`, `SetOwner`, `SetText`, a `Set*` item call or `Hide` clears a tooltip that has lines, and not on an empty one. For an item with no item data, `GetItem` answers the name in the link. The item's own lines are not added.
- **Blizzard's frames do not count as yours.** `ctx.fire` returns, and an event step counts, only the frames your addon made: a `CHAT_MSG_` event that only `ChatFrame1` registered returns 0 and fails an event step with "no frame registered".
- **Item data that loads later.** With `uncachedItems`, `GetItemInfo` and `C_Item.GetItemInfo` answer nothing for those ids and ask for the data. As in the game, the data comes in the same frame, after the code that asked: `GetItemInfo` fires `GET_ITEM_INFO_RECEIVED(id, true)`, and `C_Item.RequestLoadItemDataByID` fires `ITEM_DATA_LOAD_RESULT(id, true)`, also for an item that has data. The fake client delivers before its clock moves: at the start of the next `ctx.advance` (even `ctx.advance(0)`), and inside one after the timers of each frame and before the next frame, so the handler reads the same `GetTime` as the code that asked. `ContinueOnItemLoad` on an item with no item id raises the client's `Usage:` error. A load never fails by itself; to test a failed load, fire `ctx.fire("ITEM_DATA_LOAD_RESULT", id, false)`: as in the game, Era drops the `ContinueOnItemLoad` callbacks and Forever calls them with `(id, false)`. `C_Item.IsItemDataCachedByID`, `C_Item.RequestLoadItemDataByID`, `Item:CreateFromItemID`, `ContinueOnItemLoad` and `ContinueWithCancelOnItemLoad` work as Blizzard's `ObjectAPI/Item.lua` does: the callback never runs at once, not even for an item with data.
- **Characters.** `UnitName("player")`, `GetRealmName`, `GetNormalizedRealmName` and `UnitFullName` follow `character` and `ctx.reload({ character = ... })`.
- **Addon metadata and hidden libraries.** `C_AddOns.GetAddOnMetadata` reads your TOC's `Title`, `Notes`, `Author`, `Version` and `X-` fields, and `C_AddOns.IsAddOnLoaded` knows your addon and CheckThat. Field names ignore case, other TOC lines (`Interface`, `SavedVariables`) read nil, and an addon that is not installed answers nil. `debug`, `io`, `os` and `require` are nil in your addon's code; your test function still has them.

What is measured, read from Blizzard's source, or taken from the wiki is in [contracts](contracts.md). An offline block in a plan keeps the level it declares ([Older offline levels](authoring-plans.md#older-offline-levels)).

## Good to know

- **Which TOC runs.** `## Interface:` chooses the client: `10000`–`15999` is Classic Era, `16000`–`19999` is WoW Forever. Non-Classic interface numbers are skipped. A comma-separated list runs on each matching client with its own number. When two TOCs match the same client, client-specific suffixes win (`_Vanilla` or `_Classic` on Era, `_Camelot` on Forever), then any other suffix, then plain `MyAddon.toc`.
- **Addon name.** Your addon receives its name as the first value of `...` and in `ADDON_LOADED`. When a TOC is named after the folder, the folder name is used; otherwise the shared TOC prefix is used (so a repository folder like `my-addon-repo` still loads as `MyAddon`). TOC files in one folder that share no prefix are an error.
- **Process isolation.** Each test file runs in its own process per client with the addon folder as its working directory. Each `ct.test` gets a fresh addon load. File-scope `local` variables in your test file are shared across tests in that file, as in any Lua script.
- **Helper modules.** `require("helper")` loads `tests/helper.lua` (or `helper.lua` in your `--tests` folder). Prefer `require` over `dofile` when tests sit outside the addon folder. Globals read as `nil` by test or helper files never appear in your addon's nil-read report.
- **Printing debug values.** `print()` inside a test writes to the fake client's chat. To print to your terminal while debugging a test, use `io.write()`; `ct test` displays that output prefixed with `|`.
- **Time and script limits.** A test file running longer than 300 seconds on a client is stopped and fails. Event handlers, timers, `ctx.entry`, and `ctx.run` callbacks also run under a script-instruction budget so infinite loops fail quickly.
- **`ctx.reload()` rules.** Call `ctx.reload()` directly from your test function, not from inside an event handler or timer callback. If a run is open across `ctx.reload()`, your `OnRun` callback receives `"start"` as soon as it registers; with `checkThat = "early"` that can happen at file scope before saved variables load.
- **Fact limits.** Just like in WoW, `CheckThat.Report` keeps at most 30 facts per second per addon (advance time with `ctx.advance` if a test reports more) and ignores facts reported during `OnRun("end")` because the run closes first.
- **`ctx.entry` ambiguity.** `ctx.entry` returns `nil` both when an entry is missing and when it returns nothing. Check the boolean return value of `CheckThat.Entry(...)` to confirm registration succeeded.
- **Sandbox boundaries.** Your test function runs with Lua's standard libraries (`io`, `os`, `require`, etc.). Addon code invoked by `ctx.fire`, `ctx.advance`, and `ctx.reload` runs in the restricted WoW environment without those libraries. A function you call directly from a test (such as `SlashCmdList["HELLOCT"]()`) runs with the test's libraries.
- **Trust.** `ct test` executes your addon and test Lua with your user permissions. Only run it on code you trust.
- **Stability.** `ct test`, `ct.API` (`1`), `ct.test`, `ct.client`, `ct.interface`, and every `ctx` field are stable: future releases only add to them.
- **What unit tests do not replace.** The fake client models WoW's APIs and lets tests modify state freely. Keep a short in-game plan ([Write a plan](authoring-plans.md)) for UI layout, protected buttons, combat interactions, and live server behavior.
