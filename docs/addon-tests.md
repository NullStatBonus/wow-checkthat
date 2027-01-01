# CheckThat — Test your addon's Lua

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

`ct test` runs Lua unit tests for your addon in a fake WoW Classic client—without opening the game. You get each client's measured functions, enums, events, load order, saved variables, combat lockdown, dialogs, chat, tooltips, virtual clock, nil-read report, and [answered-nothing report](offline-and-recordings.md#answered-nothing-report). Each test gets a fresh load of your addon on every client your TOC files target.

`ct test` needs LuaJIT and, once for each game version, Blizzard's UI code: run `ct setup --ui-source` (`ct doctor --tools` checks your setup; see [Set up the tools](setup.md)). To test without Blizzard's UI code, set `level = 9` (or `CT_TEST_LEVEL=9`).

- **Related guides:** [Testing cookbook](recipes.md) · [Offline levels, shared server & secret values](offline-levels.md) · [Character & API state fixtures](fixtures.md) · [Visual & browser testing](visual-setup.md) · [Verification, scenarios, faults & mutation testing](verification.md) · [Offline test changelog](offline-changelog.md)

No tests yet? `ct init MyAddon` writes a starter smoke test that loads your addon on each client it supports. Then pass the folder that holds your addon's `.toc` files:

```sh
ct test HelloCT
```

If you keep test files outside the folder you ship, pass `--tests DIR`:

```sh
ct test MyAddon --tests tests
```

Run `ct test` with no folder argument when you are already inside the addon folder.

[Quick example](#quick-example) · [Write tests](#write-tests) · [Test options](#test-options-saved-variables-mocks-combat-and-clients) · [CheckThat integration](#test-your-checkthat-integration) · [CLI flags](#run-ct-test) · [`ctx` reference](#the-ctx-reference) · [What the fake client models](#what-the-fake-client-models) · [Good to know](#good-to-know)

## Quick example

[HelloCT](../examples/HelloCT/Core.lua) counts `BAG_UPDATE` events, saves the count in `HelloCTDB`, reports it on `/hello`, and clears it on `/hello reset`. Its [test file](../examples/HelloCT/tests/test_bags.lua) checks the counter and the facts recorded during a CheckThat run. Its [scenario manifest](../examples/HelloCT/tests/scenarios.json) names the assertions required on each client.

From the toolkit root, run:

```sh
ct test examples/HelloCT --require-scenarios examples/HelloCT/tests/scenarios.json
```

Each test starts from a fresh load of the addon, so nothing leaks between them. On macOS and Linux at level 9 and up, `ct test` prepares one client for each game version and runs each test in its own copy of it. Files and tests run in parallel, and the report keeps the same order and content. See [Fast test start and cache](#fast-test-start-and-cache) for file-state rules, caching, older modes, and environment variables.

HelloCT ships both Classic Era and WoW Forever TOCs, so the runner executes both tests on each client. A fresh load can list `HelloCTDB` under `Globals read as nil in this run` because the saved variable starts as `nil` until the addon initializes it.

## Write tests

Put test files in `<addon>/tests/` (or the folder you pass to `--tests`) named `test_<name>.lua` or `<name>_test.lua`.

- Only files that contain the word `ct.test` run, so files written for another test runner can sit in the same folder and are skipped cleanly.
- If a file registers tests through a helper function, include `ct.test` in a comment so `ct test` picks it up.
- Each file receives `ct` as `...` (`ct.API`, `ct.client`, `ct.interface`, `ct.test`) and registers tests with `ct.test(name, fn)` or `ct.test(name, options, fn)`.
- Each test function receives `ctx` (the same object available in a plan's [Lua hooks](offline-and-recordings.md#lua-hooks)). `ctx.ns` is your addon's private namespace (the second value of `...` in your addon files).
- A test passes when its function returns, and fails with the error text when it raises an error or when your addon fails to load.

### Test options: saved variables, mocks, combat, and clients

Pass a table as the optional second argument to `ct.test`.

| Option | What it controls |
| --- | --- |
| `savedVariables`, `perCharacter` | Starting saved variables and separate stores keyed by `Name-Realm`. |
| `savedVariablesFile` | [A saved variables file](#start-from-a-saved-variables-file) that the game wrote, such as one from a bug report. |
| `character`, `state`, `uncachedItems` | First character, level 9 character state reapplied on reload, and item IDs whose data starts uncached. |
| `clientState` | Level 9 areas of `ctx.state`, such as `{ gameRules = { UserAddonsDisabled = false } }`, set before the addon loads and without events. Do not pass event-only incoming message areas (`incomingChat`, `incomingAddon`, `incomingReportResult` raise; other `incoming*` areas fire no events here—use `ctx.state` inside the test). Use `clientState` for a value that your addon or Blizzard's code reads during login. A declared value replaces a recorded one, so an old recording does not block [verification](verification.md). |
| `mocks` | API answers installed before the addon loads, including named recordings. |
| `clients`, `level` | Selected clients (`"era"` or `"forever"`) and offline level (7–11, default 11; see [Offline levels](offline-levels.md)). |
| `checkThat` | [CheckThat availability or API surface](#test-your-checkthat-integration). Defaults to `"early"`. |
| `optionalDeps` | Per-test override for loading optional sibling dependencies. Omit to inherit the CLI setting. To test two independent addons together using a test-only `PairHost` addon, see [Test two addons together and optional dependencies](recipes.md#10-test-two-addons-together-and-optional-dependencies). |
| `failOnError` | Per-test error-handler policy. Defaults to `true` at level 10 and up (default level 11), and `false` (warning) at level 9. Verification forces it on. |
| `scenario` | Nonempty ID mapped to required assertion labels and optional event deliveries in a [scenario manifest](verification.md#require-specific-outcomes). |
| `predicts` | Nonempty list of plan step IDs for `ct drift --tests ADDON` and [verification](verification.md). |
| `server` | With `true` or a table (`{ delay, seed, limits }`), requests go through the [shared server](offline-levels.md#shared-server). Enabled by default at level 11. |
| `secrets` | With `true`, forbidden operations on secret values fail in addon code and `ctx.secretAnswers` is enabled (returns `false` on Era). Defaults to `true` on Forever and `false` on Era at level 11. See [Secret values](offline-levels.md#secret-values). |
| `delayedServer` | With `true`, supported server-bound changes queue until `ctx.settle()` or a positive `ctx.advance(seconds)`. |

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

- **`savedVariables` and `mocks`** use the same shape as an offline block ([Offline plan checks and recordings](offline-and-recordings.md)). Mocks are installed before your addon loads. A `{ recording = "..." }` mock reads bundled recordings plus your own folder when you pass `--recordings DIR`. To change a mock's answers while the test runs, call `ctx.mock`.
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
- **`ct.client` and `ct.interface`** tell you which client (`"era"` or `"forever"`) and TOC interface number the file is running against. Read them at file scope when mocks or recordings differ by client—mocking a function that the running client does not have fails the load.
- **`level`** keeps a test at an older offline level (7 to 11). `ct test` defaults to [level 11](offline-levels.md#level-11) (Blizzard UI code + delayed shared server + Forever dungeon unit secrecy). Run `ct setup --ui-source` once per game version, or set `level = 9` / `CT_TEST_LEVEL=9` to test without Blizzard's UI code (`ct verify-addon` ignores `CT_TEST_LEVEL`).
- **`state = { ... }`** (level 9+) sets starting character state using the same table shape as `ctx.character` and reapplies it on every reload.
- **`failOnError = true|false`** controls whether an addon error reaching the default error handler (for example through `securecall` or a template `OnLoad`) fails the test (`true` by default at level 10+, `false` at level 9; `ct verify-addon` always fails on these errors).

### Start from a saved variables file

Test with a file that the game wrote, for example from a player's bug report or an older version of your addon. Put a copy next to your test file and name it in `savedVariablesFile`:

```lua
ct.test("opens a version 2 file", { savedVariablesFile = "saved-v2.lua" }, function(ctx)
    ctx.eq(MyAddonDB.version, 3, "upgraded")
    ctx.quit()  -- saves, then logs in again
    MyAddonDB.note = "not saved yet"
    ctx.crash() -- loses the note
    ctx.eq(MyAddonDB.note, nil)
    ctx.ok(ctx.savedText():find('["version"] = 3,', 1, true), "the text of the last save")
end)
```

- Use `{ account = "saved.lua", character = "saved-char.lua" }` when the addon also has a per-character file (assigned to the first character).
- The file is parsed as data; code in it never runs (a file containing code fails the test file). A damaged file loads nothing (as in game) and names the line in the report. When the primary file is missing and a `.bak` copy sits beside it, Forever loads the `.bak` copy and Classic Era starts empty, as measured.
- A variable that your TOC does not declare is omitted with a warning. Nothing is written to disk. `ctx.savedText()` has sorted keys and omits comments the game writes for skipped values. Remove character, realm, and account names before committing a player's file.

## Test your CheckThat integration

Inside `ct test`, your addon gets CheckThat's public global `CheckThat` with the same rules as in WoW (`API_VERSION` 5: `Report`, `Entry`, `OnRun`, `ActiveRun`, `Commands`, `Snapshot`). `Report` records only while a run is open, just like in game.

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
    ctx.slash("/hello")
    ctx.eq(HelloCTDB.bags, 1, "bag count without CheckThat")
end)
```

`checkThat` controls when the global `CheckThat` appears:

- **`"early"` (default):** CheckThat loads before your addon, so `CheckThat` exists when your first file runs.
- **`"late"`:** CheckThat loads after your addon. `CheckThat` is `nil` while your files run and during your `ADDON_LOADED` handler, then `ADDON_LOADED("CheckThat")` fires before `VARIABLES_LOADED` and `CheckThat` becomes available afterward. Register your integration at `PLAYER_LOGIN` so it works without `OptionalDeps`.
- **`"missing"`:** `CheckThat` is `nil` for the entire test, matching a player without CheckThat installed.
- **`"installed"`:** Loads the full `CheckThat` addon from the sibling folder next to your addon (must be listed in `OptionalDeps` or `Dependencies`, requires level 8+ and optional deps enabled). Use it to test multiple addons side by side; start runs in CheckThat itself (`ctx.run` works only with the stand-in).
- **`{ api = n }`:** CheckThat loads early exposing only API levels 1 through `n` (`Report` 1, `Entry` 2, `OnRun`/`ActiveRun` 3, `Commands` 4, `Snapshot` 5), with `API_VERSION == n`. Values above CheckThat's `API_VERSION` fail the test.

`CheckThat` is omitted from the nil-read report because the test chooses whether it is present.

## Run `ct test`

```sh
ct test [folder] [options]
```

Options:

- **`folder`** — Path to the addon folder holding your `.toc` files. Defaults to the current folder (`.`).
- **`--tests DIR`** — Run `test_*.lua` and `*_test.lua` files from `DIR` instead of `<folder>/tests/`. Files in `DIR` that do not name `ct.test` are skipped; a file that names `ct.test` but registers no test fails.
- **`--client era|forever|both`** — Run one client only. Defaults to `both` (every client your folder has a TOC for).
- **`--name TEXT`** — Run only tests whose name contains `TEXT`.
- **`--recordings DIR`** — Add your own recordings folder created with `ct recordings -o` ([Record what your addon needs](offline-and-recordings.md#record-what-your-addon-needs)).
- **`-j N` / `--jobs N`** — Limit parallel test processes (up to 8 or CPU count; `-j 1` runs serially). Output stays in client and file order. All runs on one computer also [share test slots](#share-one-computer).
- **`--fail-fast`** — Stop running further test files after the first failing file (runs serially).
- **`--timing`** — Print to stderr where time went, slowest file first: duration, client loads, reloads, frame steps, and why a file ran serially ([Fast test start and cache](#fast-test-start-and-cache)).
- **`--no-optional-deps`** — Skip optional sibling addons by default. Required dependencies still load.
- **`--watch`**, **`--watch-interval SECONDS`**, **`--once`** — Rerun when source or tests change (default poll interval: 1 second). `--once` exits after one run.
- **`--ui-source`**, **`--ui-helper NAME`** — Require pinned Blizzard UI providers on selected loads (`--ui-helper` is repeatable and implies `--ui-source`).
- **`--confidence`**, **`--confidence-min LOW|PARTIAL|HIGH`** — Print the behavioral confidence summary and claim coverage, or fail a client below the threshold ([Behavioral confidence](verification.md#behavioral-confidence-and-claim-types)).
- **`--require-current-measurements`** — Fail if an attributed measured answer uses a nearest template, contains a redaction, or lacks a matching build.
- **`--require-scenarios FILE`** — Require the client-specific checks and optional event sequences in a [scenario manifest](verification.md#require-specific-outcomes).
- **`--strict`** — Fail if any error reaches the error handler, if an addon calls an unmodeled stub (excluding typed defaults), or if a global present in a matched local census manifest is read as `nil`.
- **`--format text|json|junit`** — Output format (default `text`). `json` writes a versioned report (formats `1`–`11`); `junit` writes JUnit XML for CI.
- **`-o FILE` / `--out FILE`** — Write the formatted output to `FILE` instead of stdout.
- **`--render DIR`**, **`--capture-interval MS`**, **`--art DIR`**, **`--wow DIR`**, **`--live`**, **`--pause-at LABEL`**, **`--replay-input FILE`** — Save an offline UI timeline or drive a paused test in a browser ([Visual testing](visual-setup.md#optional-browser-review)).

Exit codes:

- **`0`** — Every test passed (and any requested gates passed).
- **`1`** — One or more tests failed, a test file had a load or runtime error, or a requested gate failed.
- **`2`** — `ct test` could not start (no Era/Forever TOC, mismatched TOC prefixes, no matching test calling `ct.test`, no TOC for `--client`, no test matching `--name`, `--jobs < 1`, invalid `--ui-source`, or all tests excluded by `clients`).

### Share one computer

All test runs of one user share a pool of test slots across terminals, worktrees, and coding-agent sessions. In the default prepared-client mode on macOS and Linux, one slot covers the prepared Era and Forever runner pair (which forks workers inside that run); in non-zygote modes, each test-file process holds one slot.

The limit defaults to half the CPUs, or one slot per 2 GB of RAM when lower. Before starting another process, CheckThat also verifies at least 35% free memory after ~1 GB allocation, no macOS memory pressure, and load at most 80% of CPUs (falling back to one process at a time if not). Waiting time never counts toward the test timeout. Run `ct slots` to inspect limits, memory, load, and active runs. Set `CT_SLOTS=N` to override or `CT_SLOTS=off` to disable (disabled automatically when `CI` is set). See [Environment variables](setup.md#environment-variables-and-ctenv).

### Fast test start and cache

On macOS and Linux at level 9 and up, `ct test` prepares one clean client per game version and forks each test into its own copy in parallel (`-j 1` runs one client after the other). Report order and content stay identical to fresh per-test loads, and addons loaded via `C_AddOns.LoadAddOn` remain visible.

- **File-scope state & ordering:** If a test modifies file-scope Lua state, `ct test` runs that test and the rest of the file serially in one process so later tests observe the change. Files holding uncomparable state (such as a local coroutine) or calling `math.randomseed` at load time run all tests in order in one prepared process. Files using `io`/`os`/`ffi`/`package.loaded`/registry/`debug.upvalue*` (or helpers that do) run outside the prepared client in one standalone process with a fresh addon load per test (as with `CT_ZYGOTE=0`); if one test crashes or times out in such a file, remaining tests in that file stop. If a file registers a different set of tests on reload, it fails with an error. `ct test --timing` prints the reason whenever a file runs serially.
- **Random numbers & timeouts:** `math.random` resets for each load and test unless the file calls `math.randomseed` at load time. A crashed or timed-out test keeps its failure without re-running; remaining tests in the file still run in prepared-client mode. If the runner hangs for `CT_TEST_TIMEOUT + 60` seconds with no test starting or ending, `ct test` stops it and names `CT_ZYGOTE=0`.
- **Binary cache:** Prepared client data and compiled addon chunks are cached in `~/.cache/checkthat/bin-v1` (or `$XDG_CACHE_HOME/checkthat/bin-v1`; `%LOCALAPPDATA%\checkthat\bin-v1` on Windows), stamped by source content and LuaJIT build. Copies of an addon in different folders share their entries. Entries older than 14 days, and the oldest ones above 1 GB, are pruned from the default folder (never from `CT_CACHE_DIR`). Delete the folder safely at any time.
- **Older modes & Windows:** The prepared client turns off for `CT_ZYGOTE=0`, `CT_FORK=0`, `CT_FORK=1`, `--fail-fast`, browser runs (`--render`, `--live`, `ct check-plan --visual`), levels below 9, and Windows. See [Environment variables](setup.md#environment-variables-and-ctenv) for `CT_ZYGOTE`, `CT_FORK`, `CT_CACHE`, and `CT_CACHE_DIR`.

## The `ctx` reference

`ctx` is a public, stable API shared by `ct test` and offline plan [Lua hooks](offline-and-recordings.md#lua-hooks). Future releases only add fields. A plan hook can use every field except `ctx.run`.

| Field | What it does |
| --- | --- |
| `ctx.ns` | Your addon's private namespace (second value of `...`) for the current load. `ctx.reload()` creates a fresh table. |
| `ctx.client`, `ctx.level` | Running client (`"era"` or `"forever"`) and offline level (`11` by default in `ct test`, or the test's `level` option). |
| `ctx.fire(event, ...)` | Fires an event at frames your addon created that registered it; returns handler count. Raises if a handler raises or the client event catalog rejects the name or argument count. At level 9+, `ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", ...)` stores its arguments for `CombatLogGetCurrentEventInfo()` and passes zero arguments to handlers, matching WoW. |
| `ctx.combat(on)` | Enters (`true`) or leaves (`false`) combat. Entering fires `PLAYER_REGEN_DISABLED`, fires `PLAYER_IN_COMBAT_CHANGED(true)` (level 9+), and sets `InCombatLockdown()` to `true`; leaving clears lockdown first, then fires `PLAYER_IN_COMBAT_CHANGED(false)` and `PLAYER_REGEN_ENABLED`. Updates `[combat]` state drivers in the same call. Quiet when unchanged. |
| `ctx.advance(seconds)` | `ctx.advance(0)` drains due timers and queued item loads without advancing the clock or settling `delayedServer`. A positive `seconds` settles `delayedServer`, advances the virtual clock in `1/32`-second frames running due `C_Timer` callbacks and visible `OnUpdate` scripts (sending `FIRST_FRAME_RENDERED` after the first positive frame at level 9+), and returns timers run. Raises if any callback raises. |
| `ctx.settle()` | API 7. Settles queued `delayedServer` / shared-server replies and flushes due callbacks (`advance(0)`) without advancing the clock. Returns settled operations plus timers run. |
| `ctx.server` (`plan`, `act`, `happen`, `orders`, `log`) | API 11, level 9+. Controls the [shared server](offline-levels.md#shared-server) (enabled by default at level 11): delay, fail, drop, or reorder replies, act as another player, trigger server events, list recorded event orders, and inspect the server log. |
| `ctx.secretAnswers(frame, ...)` | API 11, level 9+ (Forever). Makes listed widget methods return secret values to addon code. Pass `secrets = true` in test options on dual-client tests so Era returns `false`. See [Secret values](offline-levels.md#secret-values). |
| `ctx.mock(api, answers)`, `ctx.mockCalls(api)` | Replaces or adds a mock for `api` (single rule, rule list, or `{ recording = "..." }`), keeping call counts and updating file-scope local captures; survives `ctx.reload()`. `ctx.mockCalls(api)` returns total calls in this test. Raises for disallowed or missing client functions ([Unmockable functions](offline-levels.md#unmockable-functions-and-script-limits)). |
| `ctx.character(state)` | Level 9+: sets character state and fires matching client events for changed areas (`false` clears an area; `reset = true` clears all; no argument returns a copy). Persists across `ctx.reload()`. See [Character and API state fixtures](fixtures.md) for all 81 areas and `castResult`. |
| `ctx.state(state)` | Level 9+: sets `C_*` service state and fires matching events (`false` clears an area; unknown areas raise). Calling `ctx.state()` with no argument returns live state (including `used`, `whispers`, `invites`) and marks auction data as read for Level 11 auction-query attribution. Persists across `ctx.reload()`. See [Character and API state fixtures](fixtures.md) for all 113 areas. |
| `ctx.said()` | Copy of chat lines added so far (`print`, `DEFAULT_CHAT_FRAME:AddMessage`, and filtered `CHAT_MSG_` lines), preserving color codes. |
| `ctx.slash(line)` | Runs a slash command (for example `ctx.slash("/hello count")`) like the chat box, matching `SLASH_<NAME><n>` case-insensitively and passing the trimmed argument and `ChatFrame1EditBox` to the handler as addon code. Raises if unowned or if the handler raises. |
| `ctx.sent()`, `ctx.addonSent()` | Recorded `SendChatMessage`/`C_ChatInfo.SendChatMessage` calls (`{ message, chatType, language, target }`) and level 8+ `C_ChatInfo.SendAddonMessage*` calls (`{ prefix, message, chatType, target }`). Without the shared server, outbound calls do not loop back. |
| `ctx.modifier(key, down)` | Presses (`true`) or releases (`false`) `"shift"`, `"ctrl"`, or `"alt"`; updates `Is*KeyDown()`, fires `MODIFIER_STATE_CHANGED`, and updates `[mod]` state drivers in the same call. |
| `ctx.moveCursor(frame)`, `ctx.moveCursor(nil, x, y)`, `ctx.moveCursor()` | Level 9+: moves the shared cursor to a frame's center, a UI point `(x, y)`, or screen center. Updates `GetCursorPosition`, `IsMouseOver`, `GetMouseFoci`/`GetMouseFocus`, and `IsMouseMotionFocus`. |
| `ctx.eq(got, want, what)`, `ctx.same(got, want, what)`, `ctx.ok(value, what)`, `ctx.raises(fn, text, what)` | Assertions reporting your test file and line number (and optional label for `--require-scenarios`). `ctx.same` compares tables recursively (including cycles) by raw stored keys; `ctx.raises` checks plain `text` in the error message (or any error when `nil`) and returns the error string. |
| `ctx.reload(options)` | Simulates `/reload`: fires logout events, serializes saved variables, and reloads your addon fresh (`ctx.ns` updates). Pass `{ character = { name = "Alt", realm = "Realm" } }` to switch characters. |
| `ctx.quit(options)`, `ctx.crash()`, `ctx.savedText(file)` | API 10, level 9+: `quit` logs out, saves, and logs in as a fresh session (`PLAYER_ENTERING_WORLD` reports first login); `crash` drops unsaved changes and logs in from the last save; `savedText("account"|"character")` returns the last serialized save text. |
| `ctx.entry(name, ...)`, `ctx.reports()`, `ctx.run(event, info)` | CheckThat integration helpers: call an entry registered via `CheckThat.Entry` (refused in combat), read `[addon] key=value` lines recorded by `CheckThat.Report`, and (`ct test` only, stand-in mode) open (`"start"`) or close (`"end"`) a run (`info`: `plan`, `digest`, `runId`, `addon`, `reason`). |

### UI interactions and colors

Input helpers accept a frame or its global name and act in the fake client (API 6+). Assert the resulting addon state explicitly.

| Helper | What it does |
| --- | --- |
| `ctx.capture(label[, bindings])` | Optional API 9, level 9+. Present during visual runs only; records the scene, pauses for browser input under `--live`, or binds target aliases for rendered plans ([Visual testing](visual-setup.md#verify-rendered-plan-cards)). |
| `ctx.click(frame, button)` | Dispatches a click (default `"LeftButton"`): checks visibility, enabled, and mouse-enabled state (warns at level 9+ if unpositioned via `GetRect`). Fires `GLOBAL_MOUSE_DOWN`/`UP`, respects `SetPassThroughButtons`, `RegisterForMouse`, and `RegisterForClicks`, toggles `CheckButton` before `PreClick`, and runs `PreClick`/`OnClick`/`PostClick`. On protected frames with `type`/`type1 == "macro"`, executes each `/` line of `macrotext`/`macrotext1` via `ctx.slash`. Left-clicking `"WorldFrame"` requests cursor item deletion. |
| `ctx.hover(frame)`, `ctx.leave(frame)` | Dispatches `OnEnter` / `OnLeave` (and hooks). At level 9+, `hover` moves the cursor onto `frame` (`moveCursor(frame)`) and `leave` returns it to screen center (`moveCursor()`). Hovering a new frame automatically leaves the previous one without counting a second interaction; omit `frame` in `ctx.leave()` to leave the current target. |
| `ctx.type(editBox, text, pressEnter)` | Focuses the EditBox, inserts UTF-8 characters one by one (respecting `IsNumeric` and `SetMaxLetters` at level 9+), fires `OnChar` and `OnTextChanged(true)`, and optionally fires `OnEnterPressed`. |
| `ctx.key(frame, keyName)` | Dispatches `OnKeyDown` then `OnKeyUp` on a visible keyboard-enabled frame. At level 9+, `UP`/`DOWN` on an EditBox with history lines recalls history (respecting `ctx.modifier("alt", true)` when Alt mode is enabled). |
| `ctx.drag(frame, dx, dy, button)` | Runs a synchronous drag (default `"LeftButton"`), respecting drag registration at level 9+. Moves the frame's anchor by `(dx, dy)` only if the addon called `StartMoving()` on a movable frame. At level 9+, supports `InterceptStartDrag(delegate)` (transfers capture and runs one destination `OnUpdate(0)` plus `OnDragStop` on the delegate) and `AbortDrag()`. |
| `ctx.scroll(frame, delta)` | Dispatches `OnMouseWheel` (default `1`) on a visible mouse-wheel-enabled frame, advancing one layout tick at level 9+ so newly attached scroll children have their range. |
| `ctx.tooltipLines(tooltip)` | Returns ordered `{ left, right }` text rows (defaults to `GameTooltip`; `{}` when missing or hidden). |
| `ctx.assertClean(options)` | Fails on handled errors, level 9 state violations (blocked combat actions, forbidden movement/stuck/port calls, retained frozen-table writes, retained disallowed secret keys), and taint. Pass `{ allowTaint = true }` to allow taint (state violations still fail), or `{ strictStubs = true }` to also reject unmodeled stubs and UI source failures. |
| `ctx.uiSourceInstalled(name)` | Level 9+: returns `true` if Blizzard UI Lua provided the exact global or dotted method `name`. |
| `ctx.namedTextColors(fontString)`, `ctx.itemTextColors(fontString)` | API 8, level 9+: returns copies of RGB triples for named color tags (`|cnNORMAL_FONT_COLOR:...|r`, both clients) and item quality tags (`|cnIQ3:...|r`, Forever). |

## What the fake client models

With local Blizzard UI source, restart the test process after editing source files (compiled contents are cached per process while each test gets a fresh environment). Use the table below to separate what `ct test` proves offline from what belongs in a short [in-game plan](authoring-plans.md):

| Area | Modeled in `ct test` | Test in live WoW instead |
| --- | --- | --- |
| **Client APIs & data** | Per-client globals, `C_*` namespaces, `Enum.*`, `SOUNDKIT`, `RAID_CLASS_COLORS`, `WOW_PROJECT_ID`, enUS strings, named frames, Blizzard Lua helpers, level 8 defaults, level 9 typed defaults (`(typed default)`), level 9 state models ([fixtures](fixtures.md)), and level 10–11 Blizzard UI Lua and stock windows. | Real server return values (unless recorded with CTProbe) and non-enUS localized strings. |
| **TOC & Lua 5.1** | Real TOC load order, sibling dependencies, TOC conditions/variables, XML frames/templates/fonts/mixins, `C_AddOns.GetAddOnMetadata`/`IsAddOnLoaded`, hidden `io`/`os`/`debug`/`require`, and Lua 5.1 syntax scan (including `loadstring` at level 9+). | On-screen XML layout and native pixel rendering. |
| **SavedVariables & reload** | Account and per-character SavedVariables, `/reload` lifecycle, character switching (`perCharacter`), `savedVariablesFile`, `ctx.quit()`, `ctx.crash()`, `.bak` behavior (Forever vs Era), and `ctx.savedText()`. | Real `WTF` disk writes and game `.bak` rotation timing. |
| **Frames & events** | Typed widget methods, scaled `GetRect`, `ctx.moveCursor` focus, Blizzard template children/mixins, `RegisterEvent`/`RegisterUnitEvent`/`RegisterAllEvents`, `HookScript("OnEvent")`, `Click()`, per-client event existence and payload arity, and level 10+ stock windows. | Native font rendering, hardware mouse movement, and live frame performance. |
| **Clock & combat** | Virtual clock (`1/32` s frames), `C_Timer` (next-frame nested timers at level 9+), visible `OnUpdate`, `PLAYER_REGEN_DISABLED`/`ENABLED`, `InCombatLockdown()`, blocked protected calls in combat (`ADDON_ACTION_BLOCKED`), attributes, `[combat]`/`[mod]` state drivers, and `SecureHandler*` snippets. | Hardware-triggered protected actions and full restricted-environment taint. |
| **Dialogs & chat** | `StaticPopup_Show` (slots 1–4, buttons, editbox, timeouts, escape, exclusive/override), `ChatFrame1` `CHAT_MSG_` routing, class colors, `ChatFrame_AddMessageEventFilter`, `ctx.slash`, `ctx.said`, `ctx.sent`, and `ctx.addonSent`. | Blizzard built-in slash commands (`/s`, emotes), real chat server delivery, and raid icon expansion. |
| **Tooltips & item cache** | Scanning tooltips (`TextLeftN`/`TextRightN`, colors, `NumLines`, `ClearLines`, `OnTooltipCleared`, `GetItem`), Era `OnTooltipSetItem` vs Forever `TooltipDataProcessor`, and async item loading (`uncachedItems`, `GET_ITEM_INFO_RECEIVED`, `ITEM_DATA_LOAD_RESULT`, `Item:CreateFromItemID` / `ContinueOnItemLoad`). | Real server-generated item tooltip lines for arbitrary item IDs. |

### Behavior notes

- **Functions inside measured tables:** Unmocked functions inside client tables return nothing (or a typed default at level 9+) unless mocked or seeded.
- **Frames & events:** `IsEventRegistered` is `false` for events received only via `RegisterAllEvents`; `Click()` runs `OnClick` even on a hidden button (does nothing on a disabled button or recursively inside its own click); a new `FontString:GetText()` is `nil`. `ctx.fire` counts only frames your addon created. At level 9+, `EditBox:SetText`/`Insert` run `OnTextChanged(self, false)` on the next frame if visible (`ctx.advance(0.1)`), `ScrollFrame:GetVerticalScrollRange()` updates the frame after `SetScrollChild`, `SetPoint` raises on unknown points or anchor cycles, `StartMoving` raises until `SetMovable(true)`, and `Slider`/`StatusBar` clamp values to `[min, max]`.
- **Clock & combat order:** `ctx.advance` runs due timers first, then visible `OnUpdate` scripts (`ctx.advance(1)` = 32 frames). `GetTimePreciseSec`, `debugprofilestop`, and `date` (UTC) follow the virtual clock. `ctx.combat(true)` fires `PLAYER_REGEN_DISABLED` before `InCombatLockdown()` becomes `true`; `ctx.combat(false)` clears lockdown before `PLAYER_REGEN_ENABLED`. State drivers resolve on registration, every `0.2` s, and immediately after `ctx.combat` or `ctx.modifier`.
- **Dialogs, chat, and tooltips:** `StaticPopup1`–`StaticPopup4` are not protected. `DEFAULT_CHAT_FRAME` is `ChatFrame1`, which runs `ChatFrame_AddMessageEventFilter` before addon frames (`true` hides; `false, newText, ...` rewrites). `ClearLines`, `SetOwner`, `SetText`, item `Set*`, and `Hide` fire `OnTooltipCleared` when lines exist. On Forever (level 9+), a private tooltip stays shown after `FadeOut()` and hides after `ctx.advance(2)` (excluding `GameTooltip` and Era).
- **Async item & quest loads:** `uncachedItems` return nothing on first `GetItemInfo` / `C_Item.GetItemInfo` and deliver `GET_ITEM_INFO_RECEIVED(id, true)` / `ITEM_DATA_LOAD_RESULT(id, true)` on `ctx.advance(0)`. `ContinueOnItemLoad` never runs synchronously on a first call; at level 10+, calling it again inside its own callback runs immediately. For failed loads, use unrecorded ID `999999999` or fire `ITEM_DATA_LOAD_RESULT(id, false)` (Era drops callbacks; Forever calls them with `id, false`). On Forever, `ctx.character({ quests = { loadFrames = { [1] = 5 } } })` delays `QUEST_DATA_LOAD_RESULT` by 5 virtual frames.
- **Measured contracts:** Exact client measurements and Blizzard source references live in [contracts.md](contracts.md).

## Good to know

- **Which TOC runs & addon name.** `## Interface:` selects the client: `10000`–`15999` is Classic Era, `16000`–`19999` is WoW Forever (non-Classic numbers are skipped). Client-specific suffixes (`_Vanilla`/`_Classic` on Era, `_Camelot` on Forever) beat generic TOCs. Your addon receives the folder name if a TOC matches it, otherwise the shared TOC prefix (mismatched prefixes fail with exit `2`).
- **Helper modules & debugging.** `require("helper")` loads `tests/helper.lua` (or `helper.lua` in `--tests`). Globals read as `nil` in test or helper files never appear in your addon's nil-read report. `print()` writes to fake-client chat (`ctx.said()`); use `io.write()` to print to your terminal (prefixed with `|`).
- **Sandbox boundaries & trust.** Your test function runs with Lua's standard libraries (`io`, `os`, `require`) and your user permissions—run `ct test` only on trusted code. Addon code invoked by `ctx.fire`, `ctx.advance`, `ctx.slash`, and `ctx.reload` runs in the restricted WoW environment without those libraries. Call `ctx.reload()` directly from the test function, never from inside an event or timer callback.
- **Time and script limits.** Each test has a 300-second timeout (`CT_TEST_TIMEOUT`) and a 100-million instruction budget at level 9+. See [Unmockable functions and script limits](offline-levels.md#unmockable-functions-and-script-limits).
- **CheckThat integration limits.** `CheckThat.Report` keeps at most 30 facts/second per addon and ignores facts during `OnRun("end")`. `ctx.entry` returns `nil` both when missing and when an entry returns nothing; check the boolean return of `CheckThat.Entry(...)`.
- **Widget & layout notes.** `row:GetName()` keeps the creation name even if you assign `row.name`. Use `GetWidth()`/`GetHeight()`/`GetSize()` for anchored rectangles (`GetSize(true)` reads the explicit size only). `CreateFrame("ItemButton", nil, UIParent)` works on both clients (only Forever supplies `button.Mask`; Era also accepts `"ItemButtonTemplate"`, which raises at level 9+ on Forever unless your addon defines it). Plain sliders start vertical; `MinimalSliderTemplate`, `UISliderTemplate`, and `OptionsSliderTemplate` start horizontal. Set `SimpleHTML` content before calling `GetContentHeight` (empty frames record a chosen default). Same-frame repeat `PlaySound(856, "SFX")` + `PlaySound(856)` caps confidence at PARTIAL. `C_Widget.IsRenderableWidget` uses a chosen type rule (hidden widgets qualify).
- **Blizzard windows & templates.** At level 10+, Blizzard's login screen and stock windows run from pinned UI code ([Blizzard windows](stock-windows.md); [Test against a Blizzard window](visual-setup.md#test-against-a-blizzard-window)). Unset keys on Blizzard frames read `nil`, and `CreateFrame` raises on unknown templates (at level 9, unknown templates record `templates.<name>` in `chosenDefaults` and cap confidence at PARTIAL). Late-loaded Blizzard panel errors at level 9 keep the zero-return fallback and appear under `uiSourceErrors` (rejected by `--strict` and `ctx.assertClean({ strictStubs = true })`).
- **Confidence, first login, and reports.** `--confidence` prints per-client grades (`UNTESTED`, `LOW`, `PARTIAL`, `HIGH`) and per-claim coverage (`logic`, `layout`, `drawing`, `events`, `server`); see [Behavioral confidence and claim types](verification.md#behavioral-confidence-and-claim-types). First-login nil reads of your own TOC's unseeded saved variables (and globals your addon creates while loading, like embedded `LibStub`) appear in `freshSavedReads` and do not lower confidence. For mutation testing (`ct mutate`), scenario gates (`--require-scenarios`), `expectedAbsent`, and author faults (`--faults`), see [Verify an addon](verification.md).
- **Stability.** `ct test`, `ct.API` (`11`: `server`, `ctx.server`, `secrets`, `ctx.secretAnswers`, `clientState`; `10`: `savedVariablesFile`, `ctx.quit`, `ctx.crash`, `ctx.savedText`; `9`: optional `ctx.capture`; `8`: `castResult`, `ctx.itemTextColors`, `ctx.namedTextColors`; `7`: `delayedServer`, `scenario`, `ctx.settle`, `--confidence-min`; `6`: UI input primitives, `ctx.tooltipLines`, `ctx.assertClean`; `5`: `predicts`; `4`: `failOnError`; `3`: `ctx.character`, `state`; `2`: `ctx.addonSent`, `level`; `1`: initial), `ct.test`, `ct.client`, `ct.interface`, and every `ctx` field are stable: future releases only add to them.
- **What unit tests do not replace.** Keep a short in-game plan ([Write a plan](authoring-plans.md)) for native rendering, protected hardware clicks, and live server behavior.
