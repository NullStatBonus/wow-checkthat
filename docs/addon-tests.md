# CheckThat — Test your addon's Lua

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Visual testing** · [Setup and Playwright MCP commands](visual-setup.md) (Claude Code, Codex, and Antigravity).

`ct test` runs Lua unit tests for your addon in a fake WoW Classic client—without opening the game. You get each client's measured functions, enums, events, load order, saved variables, combat lockdown, dialogs, chat, tooltips, virtual clock, the nil-read report, and a report of the game calls that answered nothing ([Answered-nothing report](offline-and-recordings.md#answered-nothing-report)). Each test gets a fresh load of your addon on every client your TOC files target.

`ct test` needs LuaJIT and, once for each game version, Blizzard's UI code: run `ct setup --ui-source` (`ct doctor --tools` checks your setup; see [Set up the tools](setup.md)). To test without that code, use `level = 9`. The [offline test changelog](offline-changelog.md) lists what changed for tests. For copy-pasteable patterns (Era vs. Forever API splits, async item loads, combat drivers, character switching, chat filters, and CTProbe recordings), see the [Testing cookbook](recipes.md).

No tests yet? `ct init MyAddon` writes a first one that loads your addon on each client it supports. Then pass the folder that holds your addon's `.toc` files:

```sh
ct test HelloCT
```

If you keep test files outside the folder you ship, pass `--tests DIR`:

```sh
ct test MyAddon --tests tests
```

Run `ct test` with no folder argument when you are already inside the addon folder.

[Quick example](#quick-example) · [Test options](#test-options-saved-variables-mocks-combat-and-clients) · [CLI flags](#run-ct-test) · [Required outcomes](#require-specific-outcomes) · [`ctx` reference](#the-ctx-reference) · [Verification workflow](verification.md)

## Quick example

[HelloCT](../examples/HelloCT/Core.lua) counts `BAG_UPDATE` events, saves the count in `HelloCTDB`, reports it on `/hello`, and clears it on `/hello reset`. Its [test file](../examples/HelloCT/tests/test_bags.lua) checks the counter and the facts recorded during a CheckThat run. Its [scenario manifest](../examples/HelloCT/tests/scenarios.json) names the assertions required on each client.

From the toolkit root, run:

```sh
ct test examples/HelloCT --require-scenarios examples/HelloCT/tests/scenarios.json
```

Each test starts from a fresh load of the addon, so nothing leaks between them. On macOS and Linux at level 9 and up, `ct test` prepares one client for each game version and runs each test in its own copy of it. Files and tests run in parallel, and the report keeps the same order and content. See [Fast test start and cache](#fast-test-start-and-cache) for file state rules, the cache, older modes and environment variables.

HelloCT ships both Classic Era and WoW Forever TOCs, so the runner executes both tests on each client. A fresh load can list `HelloCTDB` under `Globals read as nil in this run`. The saved variable starts as `nil` until the addon initializes it.

## Optional browser review

Use a toolkit with ctx 9 for these options. Ordinary tests need no visual assets, server, Node or browser. From a [working copy](visual-setup.md#preview-a-test-without-installing-playwright), save `index.html` and `scenes.json` under a private output directory. Choose a dedicated directory for each recording you want to keep. A repeat run replaces the previous timeline. It works without Node or a WoW installation.

```sh
ct test examples/RowCheck --render build/row-view --capture-interval 250
```

Open the HTML file locally. Choose a client and test. Play the timeline or select a step. Click a widget to inspect its identity, bounds, clipping, opacity and input state. Save PNG exports the scene. The warning list identifies incomplete rendering, including unresolved anchors, approximate text measurements and missing art. A font file that Chromium cannot load or an atlas without usable coordinates makes the affected visual evidence incomplete. A label without a size of its own takes the estimated size of its text, so labels anchored to it stay clear of it. "Unresolved anchor" means that the widget, or one it is anchored to, has no point.

The preview draws gradients from `SetGradient`, and text shadows from `SetShadowColor` and `SetShadowOffset` or from a font the addon made. An edit box gets the generic input box only when a template with `Input` or `SearchBox` in its name supplies one. Otherwise only the addon's own textures show. The 20 most common game fonts, such as `GameFontNormal`, `GameTooltipText` and `QuestTitleFont`, have their measured shadow or none. Text in another game font keeps a generic shadow. On Classic Era, a text that has only `SetFont` shows no shadow at all, as in the game. Give it a font object first. In a repository checkout, run `examples/PaintCheck` to see each case.

Level 9 capture records assertions, the end of a test and hook failures. The optional interval samples after virtual frames at the requested number of milliseconds. A test can make several UI changes while time stands still. Add a checkpoint for each state you need. Consecutive identical frames share one scene. A reload starts a new widget identity range.

To check overlapping windows, capture before and after `Raise()` or `Lower()`. For peers with equal strata and frame level, the viewer uses the same parent and child order as mouse focus. A change in that order creates a distinct scene even when the controls keep their size and position. Use `painted` for what you can see and `receivesPointer` for what you can click. A transparent frame can intercept input.

```lua
local driven = ctx.capture and ctx.capture("row.select")
if not driven then ctx.click(ctx.ns.selectLast) end
ctx.eq(RowCheckDB.selected, 12, "last row selected")
```

### Private artwork

Use `--art DIR` for a local extracted tree containing `Interface` and `Fonts`, or files named by numeric file ID. The resolver also checks client and build subfolders such as `era/1.15.9.71313/`. An optional `listfile.csv` maps IDs to paths with rows like `123;Interface/Icons/example.blp`. It reads the tested addon's own referenced media from its folder.

Use `--wow DIR` for a local installation with `.build.info`, `Data` and the matching build. This requires the ANSI build of CascLib 3. Set `CT_CASCLIB` to the absolute library path if needed. PNG files, uncompressed 32-bit TGA files, and supported fonts work directly. For BLP files and RLE-compressed or 24-bit TGA files, install Pillow in the Python environment used by `ct`. No assets are downloaded. The private cache is under `$XDG_CACHE_HOME/checkthat/visual` or `~/.cache/checkthat/visual`. Keep captures, recordings, images and baselines local. They can contain displayed text and artwork.

The viewer draws the fake client's UI. The optional auction tab supplement uses the local Blizzard XML source when available and flags the fallback. Supplied fonts affect browser text drawing. With an explicit `ctx.character` screen size and the matching Friz file on Forever or [Era 71313](contracts.md#era-panel-calibration), the viewer [estimates font size and line height](contracts.md#forever-panel-calibration) on the physical pixel grid. Inspect the widget for both estimates. Comparison reports list affected widgets under `estimatedFontIds`. Rendered plan checks identify estimated font metrics in the detail. The simulator on Forever (builds 71542 / 71619) and Era 71313 also [estimates Friz widths](contracts.md#forever-panel-calibration) from saved samples for plain text at sizes 10 and 12. This estimate requires an explicit screen height and works without local font files. Native measurements, frame rendering, protected input and server responses still require in-game checks.

### Compare approved screenshots

Install Node and Playwright with its matching Chromium separately for this step. Make the package available to Node through the toolkit's module path or `NODE_PATH`. Use the same Playwright and browser versions, platform, scale and local art on each run.

```sh
ct visual approve build/row-view --name "last row survives reload"
ct visual test build/row-view --name "last row survives reload"
```

Inspect the scenes before approval. The default baseline catalog is a sibling directory named `<capture>.baselines`. Use the same `--name` filter for approval and testing. Approval replaces the selected catalog atomically. Specify `--baselines DIR` to keep references separately. Test mode leaves references unchanged. It checks control state, bounds, clipping, overlap and pixel differences. Review `visual-results/results.json`, `junit.xml`, actual PNGs and the expected and difference PNGs for changed scenes. A changed or missing reference or a layout error fails comparison. Warnings alone give an incomplete verdict, a JUnit failure and exit status 3. Failed or incomplete comparisons cannot be approved. Only approve references from trusted local tests.

### Drive a paused test

The bundled RowCheck test already has the checkpoint above. Select one test and client. Start the session and open the private loopback URL printed in the terminal.

```sh
ct test examples/RowCheck --client era --name "last row survives reload" \
  --render build/interactive --live --pause-at row.select
```

Click, scroll, hover, drag and type in the scene. Advance the virtual clock manually or let it run. Use Inspect to examine a widget. Resume test returns control to Lua. The checkpoint returns true after a successful click, key, edit, drag or scroll. A static capture or a pause with observation only returns false. The helper is absent outside visual runs. Always assert the resulting Lua state.

If the browser rejects a stale target before it sends input to Lua, select a current control and try again. If an input handler throws, restart the test. A handler can change state before it fails. CheckThat stops that session and leaves any earlier recording untouched. A new `input.json` requires a unique test match. Narrow `--name` if several tests reach the same pause.

Playwright can use the same URL. Locate controls by role or within `#scene` by `data-name` or `data-id`. Await `page.evaluate(() => window.ctView.idle())` after input. Click `#resume` and check the terminal result. Only the local test controls game events. Sessions expire after 30 minutes.

```sh
ct test examples/RowCheck --client era --name "last row survives reload" \
  --pause-at row.select --replay-input build/interactive/input.json \
  --render build/replayed
```

Replay requires the same test, client, build, checkpoint and scene. It checks the sequence and hit targets again. A moved or hidden target can invalidate a recording.

### Test against a Blizzard window

Prepare the [pinned UI sources](offline-and-recordings.md). At level 9, selected stock windows use Blizzard Lua, XML and templates. See [Blizzard windows](stock-windows.md) (or open `docs/stock-windows.html` locally for full filtering) to check support for each client. Use the matching real window when testing an addon that attaches controls to it. [What level 9 cannot test](level-9-gaps.md) lists what changes without these sources.

Save this as `MyAddon/tests/test_auction.lua`.

```lua
local ct = ...

ct.test("stock auction window", { level = 9, failOnError = true }, function(ctx)
    ctx.state({ auctions = { open = true, rows = {} } })
    local era = ctx.client == "era"
    local host = era and AuctionFrame or AuctionHouseFrame
    local addon = era and "Blizzard_AuctionUI" or "Blizzard_AuctionHouseUI"
    ctx.ok(C_AddOns.IsAddOnLoaded(addon), "stock addon loaded")
    ctx.ok(host and host:IsVisible(), "auction window visible")
    ctx.ok(host:GetWidth() > 0 and host:GetHeight() > 0, "window has size")
    if ctx.capture then ctx.capture("auction.open", { Host = host }) end
    ctx.state({ auctions = { open = false } })
    ctx.ok(not host:IsShown(), "auction window closed")
end)
```

```sh
ct test MyAddon --ui-source --render build/auction-review
```

Open `build/auction-review/index.html` locally and inspect both supported clients. Add assertions for your addon's controls, then exercise a tab or button, close and reopen the window, and check for duplicate controls.

These level 9 fixtures exercise the matching Era and Forever pins.

| Window | Fixture prerequisites and opening path | Interaction |
|---|---|---|
| Auction | `ctx.state({auctions={open=true,rows={}}})`. Enable the service and use an eligible account. | `AuctionFrame` on Era, `AuctionHouseFrame` on Forever. Stock tabs and close/reopen. |
| Trainer | Set `ctx.character` money and `trainer.services`. Provide an available service with spell, cost and icon. Era also needs a header row. Call `OpenTrainer()`. | `ClassTrainerFrame`. Click Train and check fixture money and service status. `CloseTrainer()`. |
| Mail | Set `ctx.character` money, `mail.open=true`, `mail.draft={price=30}` and an inbox row with sender, subject and icons. | `MailFrame`. Check the inbox row and both mail tabs. `CloseMail()`. |
| Merchant | Set `ctx.character` money and `merchant.items` with item ID, name, price, quantity, `numAvailable`, texture and link. Call `ctx.advance(1/32)`. | `MerchantFrame`. Check a purchase and the Buyback tab. `CloseMerchant()`. |
| Macro editor | Seed `ctx.character({macros={{name="Editor",icon=134400,body="/say initial"}}})`. Call `MacroFrame_LoadUI()` and `MacroFrame_Show()`. | Edit `MacroFrameText` via `ctx.type`. `HideUIPanel(MacroFrame)` saves the change. |
| Color picker | Call `ColorPickerFrame:SetupColorPickerAndShow` with RGB, opacity, `hasOpacity`, `swatchFunc` and `cancelFunc`. | Use `SetColorRGB` on the frame (Era) or `frame.Content.ColorPicker` (Forever), then click the stock Okay/Cancel buttons and assert callback values. |

For resize tests, call `SetWidth`, `SetHeight` or `SetSize` on the addon frame or button. Check its size-dependent layout after `OnSizeChanged`. Repeating the same size produces no second notification. Check visibility, bounds, clipping and errors at each captured size.

Keep native resize dragging, color-picker swatch input, protected actions, server outcomes and actual pixel rendering in the in-game test plan. The rendered preview covers the supplied fixture and supported window paths.

### Verify rendered plan cards

Start with an existing Lua test that opens your window or changes a control. A good first check is a label with a known expected value that must fit in its viewport. Follow [Set up visual testing](visual-setup.md#run-your-first-rendered-plan), then prepare these files for the handoff gate.

1. Put the Lua test in `MyAddon/tests/`. Give it a `scenario`, list its card IDs in `predicts`, start the workflow with `ctx.run("start")`, and add guarded `ctx.capture` calls using the actual frame references.
2. Register the scenario and the exact assertion labels required on each client in `MyAddon/tests/scenarios.json`. Use a distinct label for each card in that scenario.
3. Add a detecting fault for each critical scenario in `MyAddon/tests/faults.json`. All foundation scenarios and, by default, feature scenarios require a fault. Only a noncritical feature may set `"critical": false` on its review card.
4. Use [plan format 2](authoring-plans.md#declare-rendered-checks) in `plans/rendered.yaml`. Declare `visual:` on every expanded card, including `exclude: nonvisual` or `exclude: native-only` where appropriate. Each selected client needs at least one rendered check.
5. Put a format 1 review in the sibling `plans/rendered.review.json`. Map every expanded card ID to its review entry, naming `place` for foreground cards, `scenario` and `check` for instrumented cards, `after` for prerequisites, and `live` for every player verdict. See [RowCheck's review](../examples/RowCheck/plans/rendered.review.json) and [Connect cards to tests](verification.md#connect-cards-to-tests).
6. Supply local fonts and art with `--art DIR` or `--wow DIR` where required. Missing visual dependencies produce an incomplete result (exit 3).

In [RowCheck's test](../examples/RowCheck/tests/test_selection.lua), the test selects row 12, reloads and checks the restored state. It captures immediately after the named assertion `selection facts`, before closing the panel:

```lua
if ctx.capture then
    ctx.capture("row.restore", { SelectedLabel = ctx.ns.last })
end
```

Here `row.restore` is the card ID, `SelectedLabel` is the plan's target alias and `ctx.ns.last` is the actual FontString from the current load. Use your own frame reference, including a child of a named global frame if needed. Keep the original Lua assertions. See [the scenario manifest](../examples/RowCheck/tests/scenarios.json) for its required labels. Run the selected test with `--render` and inspect its checkpoint in the local HTML file. Check the screen size, bounds, font, clipping and warnings.

For input, RowCheck places its checkpoint before the existing click:

```lua
local driven = ctx.capture and ctx.capture("row.select", { SelectButton = ctx.ns.selectLast })
if not driven then ctx.click(ctx.ns.selectLast) end
ctx.eq(RowCheckDB.selected, 12, "last row selected")
```

For an input card, the browser must hit the bound button at its center and invoke its callback once. Keep any fallback click in the branch for ordinary terminal tests. A direct `ctx.click` or `Button:Click()` on the reviewed target during browser input invalidates the result. A second button click inside the callback also fails. For an observation after an action, call `ctx.capture(cardID, {alias = frame})` immediately after the named assertion, before changing the state or advancing time. A read-only checkpoint submits no input. A frame from a previous load, a missing alias, an ambiguous text child or a repeated checkpoint blocks the check.

```sh
ct check-plan MyAddon plans/rendered.yaml --visual --art /path/to/private/art --build-dir build/rendered --out build/rendered.json
```

Use the synthetic profile only for synthetic fixtures. It allows controlled fallback font rendering. The default local profile uses the supplied media and requires the applicable art and font dependencies. Use `--art DIR` or `--wow DIR` for local assets where needed. A missing dependency is incomplete. The report ties each observation to the reviewed import, client, scenario and card. Each required check must pass. Exact text, containment, centering, visible paint and pointer hits use settled browser measurements. Browser evidence stays separate from Lua assertions, review evidence and in-game results.

On failure, inspect `plans[].visual.cases[]` in the JSON for the client, scenario, card, check ID, status and detail. Open the diagnostic crop beside the report if one was saved. The matching JUnit report is `build/rendered.junit.xml`.

- For a missing or repeated checkpoint, check the review's scenario and assertion label, the card ID and whether the test reached the checkpoint exactly once.
- For incomplete rendering, resolve the reported font, art or frame binding, and confirm the Lua test completed.
- For failed text, fit or pointer checks, inspect the scene using the same fixture, client and checkpoint. Fix the layout or input handler and rerun the full gate on both clients.

See [Verify the rendered handoff](verification.md#verify-the-rendered-handoff) for exit codes and repeatable evidence. Keep the native observations open.

## Write tests

Put test files in `<addon>/tests/` (or the folder you pass to `--tests`) named `test_<name>.lua` or `<name>_test.lua`.

- Only files that contain the word `ct.test` run, so files written for another test runner can sit in the same folder and are skipped cleanly.
- If a file registers tests through a helper function, include `ct.test` in a comment so `ct test` picks it up.
- Each file receives `ct` as `...` and registers tests with `ct.test(name, fn)` or `ct.test(name, options, fn)`.
- Each test function receives `ctx` (the same object available in a plan's [Lua hooks](offline-and-recordings.md#lua-hooks)). `ctx.ns` is your addon's private namespace (the second value of `...` in your addon files).
- A test passes when its function returns, and fails with the error text when it raises an error or when your addon fails to load.

### Test options: saved variables, mocks, combat, and clients

Pass a table as the optional second argument to `ct.test`.

| Option | What it controls |
| --- | --- |
| `savedVariables`, `perCharacter` | Starting saved variables and separate stores keyed by `Name-Realm`. |
| `savedVariablesFile` | [A saved variables file](#start-from-a-saved-variables-file) that the game wrote, such as one from a bug report. |
| `character`, `state`, `uncachedItems` | First character, level 9 state reapplied on reload, and item IDs whose data starts uncached. |
| `clientState` | Level 9 areas of `ctx.state`, such as `{ gameRules = { UserAddonsDisabled = false } }`, set before the addon loads and without events. Do not pass event-only incoming message areas (`incomingChat`, `incomingAddon`, `incomingReportResult` raise; other `incoming*` areas fire no events here—use `ctx.state` inside the test). Use `clientState` for a value that your addon or Blizzard's code reads during the login. A declared value replaces the recorded one, so an old recording does not block [verification](verification.md). |
| `mocks` | API answers installed before the addon loads, including named recordings. |
| `clients`, `level` | Selected clients (`era` or `forever`) and offline level (7–11, default 11). |
| `checkThat` | [CheckThat availability or API surface](#test-your-checkthat-integration). Defaults to `"early"`. |
| `optionalDeps` | Per-test override for loading optional sibling dependencies. Omit to inherit the CLI setting. |
| `failOnError` | Per-test error-handler policy. Defaults to `true` at level 10 and up (default level 11), and `false` (warning) at level 9. Verification forces it on. |
| `scenario` | Nonempty ID mapped to required assertion labels and optional event deliveries in a [scenario manifest](#require-specific-outcomes). |
| `predicts` | Nonempty list of plan step IDs for `ct drift --tests ADDON` and [verification](verification.md). |
| `server` | With `true` or a table, requests go through the [shared server](#shared-server). |
| `secrets` | With `true`, an operation on a secret value that Forever forbids fails in the addon's code. `ctx.secretAnswers` makes a frame's answers secret. See [secret values](#secret-values). |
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

- **`level`** keeps a test at an older offline level (7 to the newest). `ct test` runs level 11: level 9 with Blizzard's own UI code on every load and a server that replies later. See [Level 11](#level-11). Set the code up once with [`ct setup --ui-source`](offline-and-recordings.md#run-blizzards-own-ui-lua-optional). Without it the run stops and shows that command. `{ level = 9 }` tests without the code and gives the same answers as before. The typed defaults, state models, dependencies and XML frames of the newer levels can change what a test sees. Keep `{ level = 7 }` or `{ level = 8 }` until you update older tests ([Older offline levels](offline-and-recordings.md#older-offline-levels)). To keep every test that names no level at an older one, set `CT_TEST_LEVEL`, such as `CT_TEST_LEVEL=9 ct test`. The run then prints a note, and the JSON output has `sharedLevel`. `ct verify-addon` ignores it.
- **`state = { ... }`** (level 9) sets the starting character state, using the same table shape as `ctx.character`. The runner reapplies it on every reload.
- **`failOnError = true|false`** controls whether an addon error reaching the default error handler (for example through `securecall` or a template `OnLoad`) fails the test. At level 10 and up (including the default level 11), `failOnError` defaults to `true`; pass `failOnError = false` to keep it as a warning (for tests that deliberately exercise error paths, or to opt out under `--strict`). At level 9, `failOnError` defaults to `false` (warning) unless set to `true`. `ct verify-addon` always fails on these errors, including errors a custom handler consumes in a secure callback before reload.

## Test your CheckThat integration

Inside `ct test`, your addon gets CheckThat's public global `CheckThat` with the same rules as in WoW (`API_VERSION` 5, `Entry`, `OnRun`, `ActiveRun`, `Commands`, `Snapshot` and `Report`). `Report` records only while a run is open, just like in game.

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
    ctx.slash("/hello")
    ctx.eq(HelloCTDB.bags, 1, "bag count without CheckThat")
end)
```

`checkThat` controls when the global `CheckThat` appears:

- **`"early"` (default):** CheckThat loads before your addon, so `CheckThat` exists when your first file runs. WoW does this when your TOC lists `## OptionalDeps: CheckThat` (or `## Dependencies: CheckThat`), or when your addon's name sorts after `CheckThat`.
- **`"late"`:** CheckThat loads after your addon. `CheckThat` is `nil` while your files run and during your `ADDON_LOADED` handler. Then `ADDON_LOADED` fires for `"CheckThat"` before `VARIABLES_LOADED`, and `CheckThat` becomes available afterward. In game, a frame your addon created before Ace3 loads still reads `CheckThat` as `nil` inside its own `ADDON_LOADED("CheckThat")` handler; register your integration at `PLAYER_LOGIN` if you want it to work without `OptionalDeps`.
- **`"missing"`:** `CheckThat` is `nil` for the entire test, matching a player who does not have CheckThat installed.
- **`"installed"`:** The whole CheckThat addon loads, with its commands, windows and saved variables. Use it to test several addons side by side. Put the `CheckThat` folder next to your addon's folder and name it on the `OptionalDeps` or `Dependencies` line of your TOC. CheckThat then loads first, as in the game. It needs level 8 or higher and optional dependencies turned on. The test fails when CheckThat is not there. `ctx.run` works only with the stand-in, so start a run in CheckThat itself.
- **`{ api = n }`:** CheckThat loads early, as an older CheckThat would: only the functions of API levels 1 to `n` are there (`Report` 1, `Entry` 2, `OnRun` and `ActiveRun` 3, `Commands` 4 and `Snapshot` 5), and `API_VERSION` is `n`. Use it to test the guard for a function a tester's CheckThat may lack, such as `{ api = 3 }` for an addon that calls `CheckThat.Commands`. `n` above CheckThat's own `API_VERSION` fails the test.

`CheckThat` is omitted from the nil-read report because the test chooses whether it is present.

## Run `ct test`

```sh
ct test [folder] [options]
```

Options:

- **`folder`** — Path to the addon folder holding your `.toc` files. Defaults to the current folder (`.`).
- **`--tests DIR`** — Run `test_*.lua` and `*_test.lua` files from `DIR` instead of `<folder>/tests/`. Use this when your repository keeps tests outside the shipped addon folder (for example `ct test MyAddon --tests tests`). Files in `DIR` that do not name `ct.test` are skipped; a file that names `ct.test` but registers no test fails.
- **`--client era|forever|both`** — Run one client only. Defaults to `both` (every client your folder has a TOC for).
- **`--name TEXT`** — Run only tests whose name contains `TEXT`.
- **`--recordings DIR`** — Add your own recordings folder created with `ct recordings -o` ([Record what your addon needs](offline-and-recordings.md#record-what-your-addon-needs)).
- **`-j N` / `--jobs N`** — Limit parallel test processes. By default, each selected client gets a worker for the first file. Extra workers take more files, up to eight workers or the CPU count. Use `-j 1` for serial execution, running one client after the other. Output stays in client and file order. All runs on one computer also [share its test slots](#share-one-computer).
- **`--fail-fast`** — Stop running further test files after the first failing file (runs serially so the first failing file stops subsequent files).
- **`--timing`** — Also print where the time went, slowest file first: the time, the client loads, the reloads and the frame steps of each file on each client. It names the reason when a file runs its tests in order (see [Fast test start and cache](#fast-test-start-and-cache)). In the older sharing mode (`CT_ZYGOTE=0` or `CT_FORK=1`), it also counts the shared results used and the attempts discarded, with the reason (the work of a discarded copy counts, except when it crashed). The text goes to stderr and holds only counts and file names. The report and the exit code stay the same.
- **`--no-optional-deps`** — Skip optional sibling addons by default. Required dependencies still load.
- **`--watch`**, **`--watch-interval SECONDS`**, **`--once`** — Rerun when source or tests change. The poll interval defaults to 1 second. Use `--once` with watch mode to exit after one run.
- **`--ui-source`**, **`--ui-helper NAME`** — Require pinned Blizzard UI providers on selected loads. Repeat `--ui-helper` to require specific helpers. It implies `--ui-source`.
- **`--confidence`**, **`--confidence-min LOW|PARTIAL|HIGH`** — Print the behavioral confidence summary or fail a client below the chosen threshold.
- **`--require-current-measurements`** — Fail if an attributed measured answer uses a nearest template, contains a redaction, or lacks a matching build.
- **`--require-scenarios FILE`** — Require the client-specific checks and optional event sequences in the [scenario manifest](#require-specific-outcomes).
- **`--strict`** — Fail the run if any error reaches the error handler, if an addon calls an unmodeled stub (excluding typed defaults), or if a global present in a matched local census manifest is read as `nil`.
- **`--format text|json|junit`** — Output format (default `text`). `json` writes a versioned report with client builds, test results, nil reads, empty calls, handled errors, and gate failures. `junit` writes JUnit XML for CI.
- **`-o FILE` / `--out FILE`** — Write the formatted output to `FILE` instead of stdout.
- **`--render DIR`**, **`--capture-interval MS`**, **`--art DIR`**, **`--wow DIR`**, **`--live`**, **`--pause-at LABEL`**, **`--replay-input FILE`** — Save an offline UI timeline or drive a paused test in a browser. See [Optional browser review](#optional-browser-review).

Exit codes:

- **`0`** — Every test passed (and `--strict`, if set, found no gate failures).
- **`1`** — One or more tests failed, a test file had a load or runtime error, or a requested gate failed.
- **`2`** — `ct test` could not start: no Classic Era or Forever TOC found, TOC files do not share an addon name, no matching test file calls `ct.test`, no TOC for the requested `--client`, no test matches `--name`, `--jobs` is less than `1`, or every test was excluded by `clients`.

### Share one computer

All test runs of one user share a small number of test slots, also across terminals, worktrees and AI sessions. In the default prepared-client mode on macOS and Linux, one slot covers the prepared Era and Forever runner pair (which forks workers inside that run); in non-zygote modes, each test-file process holds one slot. A second run waits its turn, so your computer stays usable.

The toolkit calculates the limit from your computer: half the CPUs, or one slot for each 2 GB of memory when that is fewer. A computer with 10 CPUs and 16 GB gets 5 slots. Before each further test process starts, the toolkit also checks three things:

- At least 35% of the memory stays free after the new process takes about 1 GB.
- macOS does not report memory pressure.
- The load is at most 80% of the CPUs.

If a check fails, one test process at a time continues. The toolkit never stops a running test. Tests run at a low priority. The time a test waits for a slot does not count toward its time limit.

A run that waits prints the reason, such as `5 of 5 test slots are in use`. Use `ct slots` to see the limit, the free memory, the load and which runs hold a slot.

- `CT_SLOTS=N` sets the limit yourself, such as `CT_SLOTS=2 ct test`. The memory and load checks still apply.
- `CT_SLOTS=off` turns slots off for that run. Slots are also off when `CI` is set.

`-j N` sets how many files one run tries to test at once. It cannot go above the shared limit. Toolkits from before this feature do not use the slots.

### Fast test start and cache

On macOS and Linux at level 9 and up, `ct test` prepares one clean client for each game version and runs each test in its own copy of it. Files and tests run in parallel; `-j 1` runs one client after the other. The order and content of the report stay the same as with a fresh load for each test. An addon loaded later with `C_AddOns.LoadAddOn` stays in the client's addon list with the prepared client too.

- **File state that carries over.** If a test leaves something behind in the test file, such as a changed local, `ct test` runs that test and the rest of the file in order in one process. Later tests in the file still see the change.
- **State that cannot be compared, or `math.randomseed`.** If a file holds state that cannot be compared (such as a coroutine in a local) or calls `math.randomseed` while loading, `ct test` runs all tests of that file in order in one process with the prepared client.
- **Files, processes, `ffi`, `package.loaded`, the registry, and `debug.upvalue` functions.** A file that opens files, starts processes, or uses `ffi`, `package.loaded`, the registry, or `debug.upvalue` functions (or keeps `io`, `os`, or `package` as a value, or uses a helper that does) does not run in the prepared client. `ct test` loads it once and runs its tests in order in one process with a new load of the addon for each test, as with `CT_ZYGOTE=0`. If one test of such a file crashes or runs too long, the other tests of that file do not run.
- **Different tests on reload.** With the prepared client, if a test file makes other tests when it loads again, the file fails with a message that says so.
- **Reasons in `--timing`.** `ct test --timing` prints the reason when a file runs its tests in order because its state cannot be compared, it calls `math.randomseed` while loading, or it uses files, processes, `ffi`, `package.loaded`, the registry, or `debug.upvalue` functions.
- **Random numbers.** Random numbers start again for each load and for each test, unless the file calls `math.randomseed` while loading.
- **Crashes, time limits, and a hung runner.** With the prepared client, a test that crashes or passes the [time limit](#good-to-know) keeps its failure and does not run again, also when an earlier test of the file changed state. The other tests of the file still run (except for files that run outside the prepared client, as above). If the runner itself hangs, `ct test` stops it when no test started or ended for the time limit plus 60 seconds; the message names `CT_ZYGOTE=0`.

**Cache.** `ct test` keeps prepared client data and compiled addon files in `~/.cache/checkthat/bin-v1` (or under `XDG_CACHE_HOME`; `%LOCALAPPDATA%\checkthat\bin-v1` on Windows). Each entry carries a stamp of its source files and LuaJIT build, so an edited file never reads an old entry. `ct test` removes entries older than 14 days from the default folder. You can delete the folder safely at any time.

**Older modes and Windows.** `ct test` turns off the prepared client for `CT_ZYGOTE=0`, `CT_FORK=0`, `CT_FORK=1`, `--fail-fast`, browser runs (`--render`, `--live`, `ct check-plan --visual`), the gap trace, levels below 9, and Windows. With `CT_ZYGOTE=0`, `--fail-fast`, or levels 7 and 8 on macOS and Linux, plain tests with equal options share one addon load. Write a shared option function once at the top of the file so those options stay equal. Browser runs, the gap trace, and Windows load the addon for each test.

**Environment variables:**

- **`CT_ZYGOTE=0`** — Turn off the prepared client and use the older sharing mode.
- **`CT_FORK=0`** — Load the addon for each test, the slowest and simplest way, for a comparison.
- **`CT_FORK=1`** — Use the older sharing mode also in files whose state cannot be compared, where a result can differ.
- **`CT_CACHE=0`** — Turn off the cache.
- **`CT_CACHE_DIR`** — Move the cache to another folder (`ct test` does not remove old entries from a folder you choose).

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

- Use `{ account = "saved.lua", character = "saved-char.lua" }` when the addon also has a file per character. The character file goes to the first character.
- The file is read as data. Code in it never runs. A damaged file, such as one cut off by a crash, loads nothing: the addon starts without saved data, as in the game, and the report names the line. When the file itself is missing and its `.bak` copy is beside it, Forever loads the copy and Classic Era starts without saved data, as measured. A file with code in it fails the test file.
- A variable that your TOC does not declare is left out, with a warning.
- Nothing is written to disk. `ctx.savedText()` has sorted keys, and leaves out the comments the game writes for values it skips.
- Remove character, realm and account names before you commit a player's file.

### Require specific outcomes

A `HIGH` confidence result means the runner detected no listed simulation problems. An empty callback can earn it. To check which behaviors ran, give each test a stable `scenario` and list its expected assertion labels by client. For example, the bag counter above uses this JSON file.

```json
{
  "era": {"bags": ["bag updates", "bag updates after a second one"]},
  "forever": {"bags": ["bag updates", "bag updates after a second one"]}
}
```

For a critical event path, replace a label list with an object like this one.

```json
{"checks": ["bag updates", "bag updates after a second one"],
 "eventSequence": ["ADDON_LOADED", "BAG_UPDATE", "BAG_UPDATE"]}
```

Use event names from the selected client's catalog. The simulator counts a successful dispatch once when an addon handler, its OnEvent hook or a registered map provider’s addon OnEvent runs. Registration alone, test listeners and failed dispatches do not count. Only the target addon's own load counts for `ADDON_LOADED`. Other events can occur between matches. Repeated names need separate deliveries, including across reloads. Assert payload effects with named checks. Use a live trace to confirm actual client order.

To prove how an event arrived, replace its name with an object. This example injects a bag update during combat and requires the simulator to deliver the recovery event when combat ends.

```json
{"checks": ["combat recovery"],
 "eventSequence": [{"event": "BAG_UPDATE", "source": "injected"},
                   {"event": "PLAYER_REGEN_ENABLED", "source": "simulator"}]}
```

A direct `ctx.fire` is injected. The simulator produces events during load, reload, combat changes, character or state updates and server settlement. Setup can itself produce an event. Require separate deliveries for setup and the action under test, then assert the resulting state. A plain name accepts either source. Source applies to the immediate dispatch. It does not establish the cause of a later event.

At level 9, a game event forwarded by `EventRegistry` counts when the registered addon callback runs. This includes callbacks with bound arguments. Calling `EventRegistry:TriggerEvent` directly tests a local notification. It contributes no game event delivery. An injected event still needs a known payload contract for HIGH confidence.

At level 9, an event from the simulator or a test injection can verify a listener and still limit client confidence to PARTIAL. Look for `eventPayloads.EVENT_NAME` in `chosenDefaults`. The client catalog may list only registration, or the argument count or types may conflict with the catalog. For example, the simulator can send a nil previous GUID when a soft interaction target first appears. Both catalogs require a GUID. The callback still runs and the report identifies the assumption. For example, `ACCOUNT_MONEY` has a documented empty payload on Forever and only registration evidence on Era. The report includes the event name, never its arguments.

When you register a function wrapped by `hooksecurefunc` as an event listener, the runner checks the original function and each post-hook that runs. Addon callbacks count toward the event sequence once per successful dispatch. Test helpers and post-hooks skipped after an error do not count.

This check covers primitive types, unit tokens (UnitTokenVariant), cast bar IDs, voice IDs, timestamps, money, file IDs, numeric enums and the outer table type of structures. It also accepts spell names or IDs and checks nameplate unit strings, follower IDs, texture kits and the outer tables of frames, regions and item locations. It does not check nested contents or enum membership. An unknown field type or a nil required GUID limits confidence to PARTIAL even if the handler accepts it. An optional nil passes. Test-only listeners and registration without delivery do not lower confidence.

With source requirements, `ct test` JSON format 3 and `verify-addon` report format 6 preserve each required object in the matched or missing sequence. With plain event names, `ct test` JSON format 2 lists the matched prefix in `matchedEvents` and the remaining sequence in `missingEvents`. Text and JUnit failures show the remaining events. Label lists alone keep format 1. The `verify-addon` report includes these scenario results in format 4.

Run `ct test examples/HelloCT --require-scenarios examples/HelloCT/tests/scenarios.json` to try the full example. Each required scenario must have exactly one passing test per listed client. The name filter skips test execution but still counts scenario registrations across files. Two tests can share an ID if their client lists do not overlap. Labels match the final string argument of successful `ctx.eq`, `ctx.same`, `ctx.ok` and `ctx.raises(fn, text, label)` calls. If a labeled assertion fails, that label cannot verify the scenario even if the test catches the error and the same check passes later. A later failure also cancels an earlier success. Use separate labels for different outcomes. Pure logic tests need no clicks. Raw Lua assertions do not supply labels. Use stable labels without private data. Deliberately break each outcome once to check the test catches it.

A passing test can still list a label under `missingChecks`. For a required `ctx.raises`, pass a function or a value with a callable `__call` method. Calling a missing callback can itself throw before any addon code runs. For a required `ctx.same`, both tables must store the same keys at every level. A default supplied by `__index` cannot prove a saved field exists. Use `ctx.eq(settings.enabled, false, "effective setting")` to check the value seen by the addon. Use `ctx.eq(rawget(settings, "enabled"), false, "saved setting")` to check the stored value. If a comparison or error formatter throws and the test catches the error, the interrupted assertion leaves its label unverified. Every attempt with a required label must finish successfully, including nested calls and calls before a reload.

JUnit suite properties record each required scenario as `scenario.<client>.<id>` and each audited confidence level as `confidence.<client>`. For example, `scenario.era.bags` can be `verified` while `confidence.era` is `PARTIAL`. Existing test and gate failure counts stay the same.

With `--require-scenarios`, look for `fidelity` on each scenario with one matching test. For example, a verified scenario with `chosenDefaults: ["GetNumDisplayChannels"]` passed its assertions using a simulated channel count. Supply the channel fixture before relying on the count. A different scenario in the same file can use a mock or a measured answer instead.

The optional field lists API names for `chosenDefaults`, `typedDefaults`, `unmodeledStubs` and `uiSourceErrors`, plus `guessedKeys` and unexplained `nilReads`. It includes counts by API for `mockAnswers` and `measuredCalls`. Counts include reloads within that test. Text and JUnit show the scenario ID beside these entries. The client totals also include tests outside the manifest. An absent field does not establish live agreement. Use the client confidence report for the overall gate.

For a required `ctx.raises` check, match text in the error message itself. A match only in a Lua filename, line number or standard stack traceback leaves the check missing. For example, in `test_invalid.lua`, use `"invalid quantity"` to distinguish that error from an unrelated one. The assertion still returns the original error. Use `nil` for the text only when any error is acceptable.

A skipped, filtered, missing, duplicated, failed or unchecked case fails the gate even with `--name` or `--client`. Exit codes are 0 for success, 1 for test or gate failures and 2 for invalid input. JSON lists `scenarios` with `status` and `missingChecks`. A missing check may never have run. When a required `ctx.eq`, `ctx.same`, `ctx.ok` or `ctx.raises` assertion stops the test, look for its label in `failedCheck` on the scenario (test format 7 and verification format 14). The verification report omits undeclared labels and raw assertion values. JUnit includes gate failures. Add `--confidence-min HIGH` to check simulation limitations separately.

### Test an expected absence

Use `expectedAbsent` when an addon probes a missing client API or an optional dependency and selects a fallback. Declare the global under the client and scenario that exercise the fallback. Map it to a required assertion label in `tests/scenarios.json`.

```json
{
  "era": {
    "bags": {
      "checks": ["stock bags selected"],
      "expectedAbsent": {"OptionalBags": "stock bags selected"}
    }
  }
}
```

For this example, the addon's TOC lists `OptionalBags` in `## OptionalDeps`. The addon reads that global on startup and stores its choice in `ns.mode`. Test the resulting behavior.

```lua
local ct = ...
ct.test("stock bags without provider", { scenario = "bags", clients = { "era" } }, function(ctx)
    ctx.eq(ctx.ns.mode, "stock", "stock bags selected")
end)
```

When an optional addon's global has another name than its folder, name the folder as `provider`:

```json
"expectedAbsent": {"MyAddon_Prices": {"check": "no price data", "provider": "MyAddon_Data", "source": "fixtures/prices.lua"}}
```

The folder must be in `## OptionalDeps` and must not be installed beside the addon. `source` is a Lua file of that addon, or a sample of it, with a path from the scenario file. It must set the global, as `MyAddon_Prices = …` or `_G.MyAddon_Prices = …`. The runner reads that file and never runs it. This catches a misspelled name.

Run `ct test MyAddon --client era --require-scenarios MyAddon/tests/scenarios.json --confidence --format json`. The level 9 runner checks that the addon read the missing global before the assertion. Check the selected behavior in the assertion. A label alone cannot explain why a fallback is correct. The global must be absent until the assertion passes. After that, your addon or test may make it, for example a stand-in for the optional addon. You can also require `eventSequence` in the same object.

The verifier checks the [client and provider evidence](contracts.md#guarded-global-reads). A present global, an installed provider, a typo or an untested fallback keeps confidence conditional. Disabling optional loading cannot prove absence. An unexplained read in a different test still counts. A mock answer still limits handoff evidence.

JSON format 10 keeps raw `nilReads`. Look for the global and label in `scenarios[].expectedAbsent` and the accepted names in `confidence.<client>.expectedAbsent`. Inspect `unverifiedAbsences` for claims without proof. Older manifests keep their existing behavior.

## The `ctx` reference

`ctx` is a public, stable API shared by `ct test` and offline plan [Lua hooks](offline-and-recordings.md#lua-hooks). Future releases only add fields and never remove or change existing ones. A plan hook can use every field except `ctx.run`.

[UI interactions and colors](#ui-interactions-and-colors) · [Character events](#character-event-delivery) · [Items](#item-links) · [Quest rewards](#quest-log-rewards) · [Loot and interaction](#loot-interaction-and-playback-events) · [Incoming messages](#incoming-messages) · [Spellcast outcomes](#spellcast-outcomes) · [Fixture field contracts](contracts/state.md)

| Field | What it does |
| --- | --- |
| `ctx.ns` | Your addon's private namespace (the second value of `...` in its files) for the current load. `ctx.reload()` or a new offline group creates a new table. |
| `ctx.client`, `ctx.level` | The running client (`"era"` or `"forever"`) and offline level (`11` in `ct test`, or the `level` option of the test). |
| `ctx.fire(event, ...)` | Fires an event at frames your addon created that registered it. Returns how many handlers ran. Raises if a handler raises or the event catalog rejects the name or argument count. Unknown payloads and unchecked argument types can [limit confidence](#require-specific-outcomes). |
| `ctx.combat(on)` | Enters (`true`) or leaves (`false`) combat. Entering fires `PLAYER_REGEN_DISABLED`, fires `PLAYER_IN_COMBAT_CHANGED(true)` at level 9+ (with `UnitAffectingCombat("player") == true`), and sets `InCombatLockdown()` to `true`; leaving sets `InCombatLockdown()` to `false`, fires `PLAYER_IN_COMBAT_CHANGED(false)` at level 9+, and fires `PLAYER_REGEN_ENABLED`. State drivers (`[combat] hide`) update right after the event in the same call. No event fires when the state does not change. |
| `ctx.advance(seconds)` | Moves the virtual clock in 1/32-second frames, running due `C_Timer` callbacks and visible `OnUpdate` scripts. Returns how many timers ran; raises when a timer or `OnUpdate` raises. |
| `ctx.settle()` | API 7. Applies queued server changes and runs callbacks due now without advancing the clock. Returns the sum of settled operations and timers run. |
| `ctx.server` (`plan`, `act`, `happen`, `orders`, `log`) | API 11, level 9 and up. Controls the [shared server](#shared-server) (on by default at level 11): delay, fail, drop or reorder replies, act as another player, start server events, and inspect requests. |
| `ctx.secretAnswers(frame, ...)` | API 11, level 9 and up (Forever). Makes listed widget methods return secret values to the addon. See [Secret values](#secret-values). |
| `ctx.mockCalls(api)` | Number of times the mock for `api` has been called in this test or group. |
| `ctx.mock(api, answers)` | Replaces or adds a mock for `api` from the next call (for example `ctx.mock("GetMoney", { returns = { 990000 } })`). Accepts a single rule, a list of rules, or `{ recording = "..." }`. Keeps existing call counts and updates file-scope local captures; survives `ctx.reload()`. Raises for disallowed or missing client functions. |
| `ctx.said()` | Lines added to chat so far, in order, with color codes kept: `print`, `DEFAULT_CHAT_FRAME:AddMessage`, and `CHAT_MSG_` events your message filters let through. Returns a copy. |
| `ctx.slash(line)` | Runs a slash command (such as `ctx.slash("/hello  count")`) like the chat box: matches `SLASH_<NAME><n>` case-insensitively and passes the trimmed remainder (`"count"`) and `ChatFrame1EditBox` to the handler as addon code. Raises if no addon owns the command or the handler raises. |
| `ctx.character(state)` | Level 9: sets the character state and fires the matching client events for each changed area. Each named area replaces that area, `false` clears an area, and `reset = true` clears all areas first. Areas: `player`, `equipment` (`0`–`19`), `bags` (`0` backpack 16 slots, `-1` bank), `auras`, `quests`, `spellbook`, `known`, `talents`, `actionbars`, `group` (`party`/`raid`), units (`target`, `focus`, `mouseover`, `pet`, `targettarget`), `money`, `rest`, `instance`, `stats`, `reputation`, `skills`, `professions`, `tradeskill`, `craft`, `mail`, `guild`, `currencies`, `cooldowns`, `cursor`, `active`, `merchant`, `loot`, `lootRolls`, `screen`, `location`, `input`, `markers`, `casting`, `questgiver`, `gossip`, `pvp`, `bindings`, `channels`, `social` (`friends`, `bnet`), `mirror` (`mirrors`), `macros`, `nameplates`, `encounters`, `lfg`, `traits`, `secrets`, `chatBubbles`, plus `challenge` and `equipmentSets` (shared with `ctx.state`). Calling with no argument returns a copy. State persists across `ctx.reload()` and starts from `ct.test`'s `state` option. Unknown areas or invalid values raise. See [contracts.md](contracts.md#character-and-c_-state-models) for each area's fields. |
| `ctx.state(state)` | Level 9: sets state for `C_*` APIs and fires matching events. Areas include [incoming messages](#incoming-messages), `gameRules`, `specGroup`, `numSpecGroups`, `warMode`, `petBattle`, `petBattleData`, `petBattleQueue`, `petBattleDuel`, `petJournal`, `calendar`, `voice`, `barber`, `transmog`, `auctions`, `orders`, `tooltipData`, `challengeMode`, `mounts`, `equipmentSets`, `lossOfControl`, `lootHistory`, `engravings`, `keystone`, `challenge`, `azerite`, `scenario`, `areas`, `mapGroups`, `tracking`, `toyBox`, `restrictions`, `flags`, `overlays`, `summons`, `petSpells`, `zonePvP`, `editMode`, plus `gossip`, `friends`, `bnet`, and `secrets` (shared with `ctx.character`). `false` clears an area; unknown areas raise. Calling with no argument returns the live state (including recorded `used`, `whispers`, and `invites`). Persists across `ctx.reload()`. See [contracts.md](contracts.md#character-and-c_-state-models) for each area's shape. |
| `ctx.addonSent()` | Level 8: addon messages sent so far (`C_ChatInfo.SendAddonMessage` and its kin), each `{ prefix, message, chatType, target }`. Without the [shared server](#shared-server) nothing is sent, so no `CHAT_MSG_ADDON` comes back. |
| `ctx.moveCursor(frame)`, `ctx.moveCursor(nil, x, y)`, `ctx.moveCursor()` | Level 9: puts the cursor at the center of a frame, at a point (UI units), or back at the center of the screen. It is the one cursor `ctx.character({ input = { pointer = ... } })` also moves: `GetCursorPosition` and `IsMouseOver` read it, and the mouse focus (`GetMouseFoci`, `GetMouseFocus`, `IsMouseMotionFocus`) is the topmost visible, mouse-enabled frame under it. Raises below level 9. |
| `ctx.sent()` | Recorded `SendChatMessage` and `C_ChatInfo.SendChatMessage` calls so far, each `{ message, chatType, language, target }`. Without the [shared server](#shared-server) nothing is sent, so no chat event comes back. |
| `ctx.modifier(key, down)` | Presses (`true`) or releases (`false`) `"shift"`, `"ctrl"`, or `"alt"`: updates `IsShiftKeyDown` etc., fires `MODIFIER_STATE_CHANGED` (`"LSHIFT"`, `1` or `0`), and updates state drivers in the same call. |
| `ctx.eq(got, want, what)` | Raises `what: expected want, got got` when `got ~= want`. The error starts with your test file and line number. |
| `ctx.same(got, want, what)` | Compares each pair of tables once, including cycles. A custom `__eq` cannot skip a pair. Raises with the first differing path, such as `t.a.b: expected 2, got 1`. |
| `ctx.ok(value, what)` | Raises `what: expected a true value, got value` when `value` is `false` or `nil`. |
| `ctx.raises(fn, text, what)` | Calls `fn` and raises unless `fn` raises an error containing plain `text` (or any error when `text` is `nil`). Returns the error string. |
| `ctx.reload(options)` | Simulates `/reload`: fires logout events, serializes saved variables, and reloads your addon fresh (`ctx.ns` updates to the new table). Pass `{ character = { name = "Alt", realm = "Realm" } }` to switch characters (account saved variables carry over; per-character ones switch to that character's store). |
| `ctx.quit(options)` | Level 9: logs out, saves and logs in again as a new session. `PLAYER_ENTERING_WORLD` says it is the first login. Takes the `character` option of `ctx.reload`. |
| `ctx.crash()` | Level 9: ends the session with no logout event and no save, then logs in again with the last saved values. |
| `ctx.savedText(file)` | Level 9: the text of the last save. `file` is `"account"` (default) or `"character"`. |
| `ctx.entry(name, ...)` | Calls an entry your addon registered under its own name with `CheckThat.Entry`, running as addon code, and returns its values. Returns `nil` when no such entry exists. Raises if the entry raises or during combat. |
| `ctx.reports()` | Returns a list of `[addon] key=value` strings recorded by `CheckThat.Report` in the current load. |
| `ctx.run(event, info)` | `ct test` only. `"start"` opens a run of a plan for your addon; `"end"` ends it, firing `CheckThat.OnRun`, updating `CheckThat.ActiveRun`, and toggling `CheckThat.Report`. `info` may set `plan` (default `"Test plan"`), `digest`, `runId`, `addon` (default yours), and `reason` for `"end"` (`"ended"`, `"replaced"`, or `"deleted"`). An open run survives `ctx.reload()`. |

### UI interactions and colors

These helpers act in the fake client. The input helpers accept a frame or its global name. Asserting the resulting addon state is part of the test.

| Helper | What it does |
| --- | --- |
| `ctx.capture(label[, bindings])` | Optional ctx 9, level 9. Available during visual capture only. Record the current scene and optionally pause for input. For a rendered plan, label is the card ID and bindings maps its target alias to the live frame. |
| `ctx.click(frame, button)` | Dispatches a click, defaulting to `"LeftButton"`. Checks visibility and whether the frame accepts input. At level 9 it warns when the frame has no place on the screen, because a player cannot click it. |
| `ctx.hover(frame)`, `ctx.leave(frame)` | Exercise enter and leave scripts. Moving to another target leaves the previous one. Omit the frame from `ctx.leave()` to leave the current target. |
| `ctx.type(editBox, text, pressEnter)` | Focuses the box, inserts characters and dispatches `OnChar` and `OnTextChanged`. Pass `true` to dispatch `OnEnterPressed` after typing. |
| `ctx.key(frame, keyName)` | Dispatches `OnKeyDown` then `OnKeyUp` on a visible frame with keyboard input enabled. |
| `ctx.drag(frame, dx, dy, button)` | Simulates a drag with offsets `dx` and `dy`. Defaults to `"LeftButton"`. Level 9 respects the frame's drag registration. |
| `ctx.scroll(frame, delta)` | Dispatches `OnMouseWheel` on a visible wheel-enabled frame. Defaults to `1`. |
| `ctx.tooltipLines(tooltip)` | Returns ordered `{ left, right }` text entries. Defaults to `GameTooltip`. A missing or hidden tooltip returns an empty list. |
| `ctx.assertClean(options)` | Rejects handled errors, state violations and taint. `allowTaint = true` permits taint. `strictStubs = true` also rejects unmodeled stubs and UI source failures. |
| `ctx.uiSourceInstalled(name)` | Level 9. Checks whether Blizzard UI Lua provided the exact named helper or dotted method path. Assert its effect separately. |
| `ctx.namedTextColors(fontString)` | API 8, level 9. Copies the RGB triples of recognized named color tags, keyed by tag name. |
| `ctx.itemTextColors(fontString)` | API 8, level 9 on Forever. Copies the RGB triples of recognized item quality tags, keyed by quality number. |

The simulated input helpers, tooltip reader and clean check are available from API 6. See [Request traces and client services](#request-traces-and-client-services) for examples of refreshing color snapshots.

### Character event delivery

At level 9, register addon handlers before you change a fixture. Assert the value read inside each handler. These transitions simulate client behavior. Their timing and order have not been measured in game.

- Set each entry in `stats.attributes` to a number for an unmodified stat or four finite numbers in order, for example `{25, 30, 6, -1}` for base, effective, bonus and penalty. Unspecified attributes use estimates at the current player level. On Era, `stats.defense` accepts a base value or a pair of base and modifier. Set `instance.hasWorldTier=true` to change the eleventh result of `GetInstanceInfo()` from false.
- Set `stats.rangedExpertise` and `stats.pvpItemLevel` for the third expertise and item level results. Set `stats.attackSpeed[3]` for ranged speed on Forever. Leave the second entry nil for no offhand. A Forever `cooldowns.inventory[slot]` row can set `isOnGCD = true`.
- Change `stats.attributes`, `stats.attackSpeed` or `stats.rating` to exercise `UNIT_STATS`, `UNIT_ATTACK_SPEED` or `COMBAT_RATING_UPDATE`. Repeating a snapshot leaves those events quiet.
- An accepted player cast sends `UNIT_SPELLCAST_SENT` before start or instant success. Match the cast GUID across callbacks. A pending target does not send a request.
- Use a spell ID, name, or the link from `C_Spell.GetSpellLink` to query a player spell. Current spellbook entries take precedence over harvested names and icons. Set `player.spellCosts[spellID] = {}` to model a spell with no cost. Omit that entry to allow a recorded cost.
- Set `passive`, `disabled` or `noMana` on a player spell to control `C_Spell.IsSpellUsable` by ID or name. Any true flag prevents use. Only `noMana` sets the second result. Read both during `SPELL_UPDATE_USABLE`. Set `helpful`, `harmful` and `passive` individually to override the corresponding spell checks. Omitted flags retain their idle answers when no related flag is set.
- On Forever, `C_SpellBook.FindSpellBookSlotForSpell` searches the player book by ID, name or link. Set `hidden=true`, `future=true` or `offSpec=true` on a spell row, or set `offSpecID` on its tab. These rows require the corresponding search flag. A future row alone does not grant a known or usable spell. Active matches take priority. Flyouts participate by default. Use `{id=71, flyoutID=71}` with `flyouts[71].slots`, or supply member IDs in `flyout` on the row.
- Add an unknown ID to `spellbook.tabs[i].spells` to exercise `LEARNED_SPELL_IN_SKILL_LINE`. The first matching tab supplies the skill line index. Change an existing spell's `disabled`, `passive` or `noMana` flag to change usability. Change the number or identity of `player.forms` to refresh the shapeshift list.
- Keep each member's GUID stable across group updates. Disconnect and reconnect a member to exercise the disable and enable events. Transfer leadership to exercise `PARTY_LEADER_CHANGED`.
- Switch `rest.resting` to change resting status. Set `merchant` to a vendor table to open it, replace the table to update it and use `false` to close it. `ctx.reload()`, `ctx.quit()` and `ctx.crash()` close the vendor, mail and trainer windows, as the game does. Set the area again to open one.
- Set `merchant = { canRepair = true, repairAllCost = 33 }` for a 33 copper quote. A successful repair or an equipment replacement clears it. Supply a new quote with new equipment. Without a quote, each damaged slot uses its `repairCost` per point or an estimated 10 copper per point.
- Set `autoLootDefault` before opening a loot window. Both loot events receive the setting. On Forever, `C_AutoLoot.SetUseAutoLootToggle` overrides the next window.
- Select a reachable flight with `TakeTaxiNode` to lose control. Give the route a positive `legSeconds` and advance time to land and regain control.

### Classic panel fixtures

- Era spell queries accept spell identifiers. Use a one-based index with `"spell"` or `"pet"` for bank queries. Supply `levelLearned`, `abilityRank`, `autoAttack`, `consumable` or `classTalent` on spell rows. `GetCurrentLevelSpells(level)` returns separate IDs.
- For Era crafting, set `craft.name`, `rank`, `max` and `recipes`. Use `header = true` to group rows. Header index zero expands or collapses all groups. The selected recipe keeps its identity while hidden.
- Era faction calls use visible indices. Bulk header changes preserve the watched faction. Set `canToggleAtWar` on eligible rows.
- Era auction cancellation uses a visible owner row while the auction house is open. Set `cancelCost` in copper to override the simulated fee. Cancellation updates the purse and queues an owner list refresh. It does not deliver mail. Use `SortAuctionItems` on an existing query and advance the clock before checking order.
- With pinned Forever UI Lua, auction house, trainer and generic trait entry points use Blizzard bootstrap scripts. Actual panels still require a successful addon load.

### Spell and panel transitions

Era spellbook rows accept `hidden`. The legacy autocast commands accept a pet action name or spell ID, or a slot with book type `pet` or `spell`. Mark the row `autoCastAllowed = true`. A changed pet setting refreshes the pet bar. Forever reads `levelLinkLocked` from the spellbook first and then from matching action slots.

For automatic repeat, seed a spellbook row with `autoRepeat = true` before adding its ID to `ctx.character({ active = { 75 } })`. Removing it signals the end of repeat.

Use `open = true` on `ctx.character` areas `trainer`, `tradeskill` and Era `craft`, or on `ctx.state` area `auctions`, to deliver the panel opening event. A replacement snapshot without the flag closes that panel. You can seed background data without opening a panel.

### Input and effect events

At level 9, widgets also follow the client on these points:

- A click flips a `CheckButton` before `PreClick`. Read `GetChecked()` in the handler. Do not call `SetChecked` before the click in a test.
- `Button:Click()` does nothing on a disabled button, or inside its own click.
- `Slider` and `StatusBar` keep the value between the minimum and the maximum.
- `EditBox:SetText` and `Insert` run `OnTextChanged(self, false)` in the next frame, if the box is visible. Call `ctx.advance(0.1)` before you check the result. `SetMaxLetters` cuts the text. A numeric box takes typed digits only.
- `ScrollFrame:GetVerticalScrollRange()` is 0 until the frame after `SetScrollChild`. Call `ctx.advance(0.1)` before you check it. `ctx.scroll` acts in a later frame, as a player does.
- `SetPoint` raises for an unknown point, an anchor to itself and an anchor cycle. `CreateFrame` raises for an unknown frame type.
- `StartMoving` raises until `SetMovable(true)`.

At level 9, an accepted `ctx.click` delivers `GLOBAL_MOUSE_DOWN` and `GLOBAL_MOUSE_UP` before the corresponding frame scripts. `IsMouseButtonDown` sees the button held during the down phase. A pass-through click skips that target.

Use `ctx.state` to replace each list. Set an area to `false` to clear it.

- `lossOfControl = { { spellID = 853, locType = "STUN", duration = 4 } }` sets player effects. Add `byUnit = { target = { ... } }` inside the same table for another unit. Additions carry the unit and one-based effect index. Updates carry the unit. Spell ID, effect type and start time identify a continuing effect.
- `overlays = { 78 }` activates an action button glow. For a screen overlay, replace the ID with a record containing numeric `spellID`, `overlayFileDataID`, `locationType`, `scale`, `r`, `g` and `b`. The harness delivers callbacks without drawing the effect.
- `summons = { party1 = true }` signals the affected unit. `restrictions = { [1] = true }` signals the restriction type and resulting state. Repeated values stay quiet.

### Skills, loot and world markers

Set `skills` and `professions` with `ctx.character`. Mark a skill row `abandonable = true`. Era uses the visible row in `AbandonSkill`. Forever uses the skill line ID in `C_SkillInfo.AbandonSkill`. A successful change updates the profession before `SKILL_LINES_CHANGED`.

A profession row can set a unique positive `index`. Otherwise it uses its position. Forever supports `secondary4` and `secondary5` after the five existing positions. For example, set `professions = { prof1 = { index = 6, name = "Mining" } }` and use `GetProfessionInfo(6)`. On Era a skill header has no description field.

Set `talents.tabs[i].isUnlocked` to false to test a locked tab. Era talent rows accept `exceptional` and `hasGoldBorder` independently of prerequisites. Set `pet.spells` for the pet spell count. An explicit `ctx.state` value for `petSpells` takes precedence in the namespaced query.

A unit can supply `creatureType` and `creatureTypeID` together. On Era, use `quests[i].questTag` for the tag text and `displayQuestID = true` to show the ID in the quest list. Forever quest rows can set `baseRewardXP` separately from `rewardXP`. On Forever, `pvp.scores[i].preMatchMMR` supplies both the displayed rating and the sort key. The earlier spelling `prematchMMR` also works.

On Era, give the master looter an unfinished `ctx.state` loot history row with `isMasterLoot = true` and eligible players. `C_LootHistory.GiveMasterLoot` records the winner without transferring inventory. On Forever, use `lootRolls.duration` on each roll to distinguish its duration from the remaining time.

Use a group leader or raid assistant for `PlaceRaidMarker` and `ClearRaidMarker`. Check active slots 1 through 8 after `RAID_TARGET_UPDATE`. The simulation does not place markers at world coordinates.

### Bank slots and minimap zoom

To test bag transfers, register for `CURSOR_CHANGED`, `ITEM_LOCK_CHANGED`, `ITEM_LOCKED` and `ITEM_UNLOCKED`. Call `C_Container.PickupContainerItem` on the source and destination, then `ctx.advance(0)`. Read `GetCursorInfo()` inside each callback. The queued callbacks retain their cursor values even when both calls run before the frame advances.

On Era, `ctx.state({ bank = { open = true, purchasedSlots = 1, maxSlots = 6, slotCosts = { [2] = 40 } } })` prices the next bag slot at 40 copper. Set the purse with `ctx.character({ money = 100 })`. A successful `PurchaseSlot()` updates the purse and purchased count before callbacks. Missing prices display a typed default of zero and block purchase. Close with `CloseBankFrame()`.

On both clients, changing the main minimap zoom with `Minimap:SetZoom(n)` delivers `MINIMAP_UPDATE_ZOOM`. Repeating the same zoom stays quiet.

### Dialog and account fixtures

At level 9, use `ctx.character` for these state transitions.

- Open an `interaction` with type `Enum.PlayerInteractionType.GuildTabardVendor` or `PersonalTabardVendor`. Set `tabardCost` in copper and `tabardCanSave` to enable saving. A model save sets `tabardSavePending`. Supply the next interaction snapshot for the server result.
- Set `social.connected = true` and supply `social.bnet` accounts with stable `bnetAccountID` values. Change `online` to test presence. The initial snapshot and reconnect do not announce sign-ins. An explicit `social.invites` list initializes the invitation count. Add a request with a new `inviteID` and a `bnetAccountID` to trigger an invitation.
- With a group present, `C_PartyInfo.DoCountdown(5)` starts a five-second countdown. The callback supplies the player GUID, remaining and total seconds, a true chat flag and the player name.

Use `ctx.state` to set `itemText.fullPage = true` on an open book. For a widget prompt, supply `genericWidgetDisplay` with numeric `frameWidth` and `frameHeight`. Optional fields include `uiWidgetSetID`, `title`, `uiTextureKit`, `extraButtonText` and `closeButtonText`. Acknowledge leaves the prompt active. Close clears it. The fixture tests data delivery separately from XML layout.

### Session and NPC fixtures

At level 9 the addon runs in game, including before login. The first load reports `C_Glue.IsFirstLoadThisSession()` as true. A UI reload reports false. Supply an existing NPC token in `interaction.unit` to reopen a closed valid interaction with `C_PlayerInteractionManager.InteractUnit`. The fixture resolves `anyinteract` to this token or the target. It does not search nearby units. Item and vocal error sounds track local playback without audio output.

### Speech playback

Configure a local voice, queue a line, then advance through the playback states. Use the ID recorded in `ctx.state().voice.requests`. The first request in a fresh queue has ID 1.

```lua
ctx.state({ voice = { voices = { { voiceID = 5, name = "Guide" } } } })
C_VoiceChat.SpeakText(5, "Ready", 0, 80)
ctx.advance(0)
ctx.state({ voicePlayback = { utteranceID = 1, playing = true } })
ctx.state({ voicePlayback = { utteranceID = 1, playing = false } })
```

For a failure, replace the final update with `ctx.state({voicePlayback={utteranceID=1,failure=13}})`. Use a failure code from `Enum.VoiceTtsStatusCode`. Success and enqueue status are invalid here. Stopped or completed requests ignore late updates. No audio plays.

Changes to `voice.pttPressed`, `voice.silenced`, `voice.speakForMeAllowed` and `voice.speakForMe` update their respective listeners. Provider selection affects speech availability and activity. Set `pushToTalkSetting` on an existing channel for its separate string callback.

## Conditional compatibility fixtures

Use these level 9 options when a test depends on an assumption in the [support rubric](support-rubric.md). A supplied result that the addon uses records `inferred.<name>` in `chosenDefaults`. Confidence stays PARTIAL. Omit the assumption in a separate test to check the fallback. These options do not activate unavailable features.

### Exercise unavailable subscriptions

In a test that depends on registration at startup, supply the character snapshot before the addon loads.

```lua
ct.test("falls back to the current bank event", {
    clients = { "forever" },
    state = { unavailableEvents = { PLAYERBANKBAGSLOTS_CHANGED = true } },
}, function(ctx)
    ctx.ok(ctx.ns.bankFrame:IsEventRegistered("BANK_TABS_CHANGED"))
    ctx.ok(not ctx.ns.bankFrame:IsEventRegistered("PLAYERBANKBAGSLOTS_CHANGED"))
end)
```

Replace `ctx.ns.bankFrame` with the frame under test. For a later registration, set `ctx.character({ unavailableEvents = { ACCOUNT_MONEY = true } })` on Era. Era also accepts `HONOR_LEVEL_UPDATE` and `SUPER_TRACKING_CHANGED`. Use `unavailableEvents = false` to allow future registrations again. Existing subscriptions remain intact. The frame does not register the selected event. The test does not assume a particular native error, change event validity or send the event. A refused attempt is traceable as `registration-refused` and the addon records `inferred.eventRegistration.<event>`.

### Supply unknown result fields

Use a tuple such as `{ n = 3, [1] = 42, [3] = false }` for three results with a nil in the middle. Set `n` from 0 through 64, including trailing nils. Each read returns a fresh copy. Only the supplied field layout is tested. The numbers below are test inputs.

```lua
local result = { n = 3, [1] = 42, [3] = false }
ctx.character({
    achievements = { [5] = { rewardResults = { result } } },
    lfg = { roleCheck = { members = { { roleResult = result } } } },
})
```

| Read | Input and selection rule |
|---|---|
| Achievement | `GetAchievementReward(5, 1)` selects the first result. `GetAchievementNumRewards(5)` uses the list length. An explicit count must match. |
| Group finder | `GetLFGRoleUpdateMember(1)` selects the first member of the active role check. `GetNumScenarios()` counts `lfg.scenarioChoiceOrder` when supplied. |
| Inspection | Put `inspectResult` on `target.specializations[i].talents[j]`. After inspection is ready, `GetInspectTalent(i,j)` uses only the same target GUID. |
| PvP | Set `pvp.warGameQueueStatus` for the zero-argument read. On Era, `pvp.arenaSeasonUsesTeams=true` and `pvp.arenaTeams[i].gdfInfo` supply the team query. |
| Forever talent | Map `traits.pvpTalentIDsBySpecialization[specID][index]` to a known `traits.pvpTalentInfo` ID. The getter uses the existing ID result. |
| Forever trade | Put separate tuples in `trade.playerCurrency` and `trade.targetCurrency` for an open trade. A request alone has no offer. |
| Forever archaeology | Use `ctx.state({ archaeology = { races = {}, iconResults = { result } } })`. The getter uses a one-based index. |
| Forever treasure picker | Supply `quests.treasurePicker={questID=71, items={result}}`. Read the count or an item by index and optional matching quest ID. |
| Forever task map | Supply `quests.taskPOIOrder[mapID]` with an ordered list of IDs. Select that map. Pass a fresh table to `GetTaskPOIs` for eligible task IDs. The no-argument form has no inferred result. |

### Choose a local effect

- In `ctx.character`, set `guild.masterAbsent` on a named guild. This does not confer permissions. For loot, supply `loot.portraitTexture` and a loot row. `SetLootPortrait(frame)` updates the existing `frame.PortraitContainer.portrait` texture.
- In `ctx.state`, set `account.debugDashboardEnabled`. On Forever, set `account.wowLabsMatchmakingMember`, or set `account.kioskEnabled=true` with `account.kioskSession.shouldDeleteAllCharacters`. All are booleans. No session starts or ends. Level 7 or later also accepts an explicit startup or runtime mock of `Kiosk.ShouldDeleteAllCharacters` when the selected client lists that function. A mock remains separate from a fixture.
- Use `ctx.state({arrowCallouts={ids={[42]=true}, hide=true}})` to let a hide call remove ID 42. On Forever, `garrison.monument={trophies={}, open=true}` permits a local close and its callback once.
- On Era, `ctx.state({lootHistory={expiration=0}})` lets the setter and getter share a nonnegative number. No roll expires. With `auctions={open=true, captureStartAuction=true}`, fill a sell slot. Inspect `ctx.state().auctions.startAuctionRequest` for the legacy five-argument request. No item moves and no listing posts through this call.
- For a named widget, provide only the effects you intend to test. The sample values specify assumptions. The offline clock, rendered image and native actor ownership stay outside the test.

```lua
ctx.state({ widgetEffects = {
    Preview = { stepSeconds = 0.25, centerX = -13, centerY = 8 },
    InputBox = { resetComposition = true },
    Scene = { takeActorIndex = 2 },
} })
```

Inspect `ctx.state().widgetEffects.Preview` for `elapsedSeconds` after `AdvanceTime()` or the two coordinates after `ZeroCachedCenterXY()`. With `input.composing=true`, only the focused edit box can reset composition. The first successful `TakeActor()` removes the specified index from the scene list once. Clear all assumptions with `ctx.state({widgetEffects=false})`. Other named widgets and anonymous widgets keep their ordinary defaults.

## Instance, map and service callbacks

At level 9, call `SetTaxiBenchmarkMode` or `SetAllowLowLevelRaid` with a boolean. Each change sends one enable or disable event. Repeating the value sends none.

Use `ctx.character` to enter a named instance. Supply `instanceID` and `type` to distinguish entries. Give the instance `dailyResetSeconds` for a daily welcome. For a raid use `raidReset = { seconds = 93799, locked = true, extended = true }`. Era reports days, hours, minutes and a lock flag. Forever reports seconds and lock and extension flags. With a group, set `differentFromParty = true` to signal a mismatch. Finish loading before expecting a welcome. A resize alone does not repeat it.

Change journal difficulty with `EJ_SetDifficulty`. Complete the selected instance's loot row with a name or link in the next journal snapshot. Close an open Adventure Map with `ctx.state({ adventureMap = false })`. On Forever, change its `insets` or update `questgiver.available` entries marked `adventure = true` while open. Completing the last `location.archaeologyFind` also signals digsite completion on Forever.

Use successive `ctx.state` snapshots for the following service callbacks.

- Open `blackMarket` with `open = true`. Its one-shot `notices` accept `outbid` and `won` rows with `marketID` and `itemID`, or `unavailable = true`. On Forever, use `auctions.notices.itemKeyInfoReceivedID` when item metadata arrives.
- Change dye category or color rows by ID in `dyes.categories` or `dyes.colors`.
- Set `azerite.location` to an existing item and change its equipment status, `enabled`, `atForge` or essence ranks. Set `lootedEmpoweredItemLink` for a loot notice. Clear the link before repeating the same drop.

These fixtures exercise addon reactions. They do not establish access to a live service or measure server timing.

## Calendar and auction responses

At level 9, use `ctx.state` with these fields. Keep other rows you need when replacing a snapshot.

- Set `calendar.actionPending=true`, then clear it. Listeners can check `C_Calendar.IsActionPending()` during each callback. Supply `calendar.alarm={title="Gather",hour=18,minute=30}` for one reminder. Set `calendar.updateError={errorReason=key}` for an error. Use a localization key and add either a nonnegative `count` or a `playerName` for the formatted variants. Alarms and errors do not persist.
- With [pinned UI sources](offline-and-recordings.md), run `ct test MyAddon --ui-source`. Call `C_AddOns.LoadAddOn("Blizzard_AuctionUI")` on Era or `C_AddOns.LoadAddOn("Blizzard_AuctionHouseUI")` on Forever. Your `ADDON_LOADED` handler can then read `AuctionCategories` and its nested filters. To test recipe subcategories, call `ctx.state({auctions={subClasses={[Enum.ItemClass.Recipe]={0,1}}}})` before the first load. With pinned sources this also creates the hidden auction window. Use `ctx.state({auctions={open=true,rows={}}})` to open it and `ctx.state({auctions={open=false}})` to close it. An explicit load is optional. The same frame returns on reopen. Without source, tests get the auction events and can supply their own window.
- For auction notifications on either client, supply `auctions.notices={newBidID=91,expiredID=92,scriptDeprecated=true}`. Each field is optional. The notification alone leaves ownership unchanged.
- On Forever, set `auctions.dropNextQuery=true` to reject one otherwise ready query. Set `auctions.failNextBrowse=true` to fail the next accepted browse request. Call `ctx.advance(0)` to deliver queued results. A dropped request produces no response. Successful browse pages report one nil argument to `AUCTION_HOUSE_NEW_RESULTS_RECEIVED`. Item and commodity pages report an item key.

## Character and activity changes

Use `pet.actions[slot].inRange` to set the last two results of `GetPetActionInfo`. Omit it for no range check. Set it to `false` for out of range or `true` for in range. A token command such as Follow has no idle cooldown timer. An explicit `cooldowns.petactions[slot]` overrides this default.

Set `pet.spellbook[slot]={spellID=201,name="Claw",texture=132140}` independently of `pet.actions` and the player book. Optional fields are `rank` and `passive`. For slot reads use `BOOKTYPE_PET` on Era and `Enum.SpellBookSpellBank.Pet` on Forever. For membership use `IsSpellKnown(201, true)` or `C_SpellBook.IsSpellKnown(201, Enum.SpellBookSpellBank.Pet)` on either client. `IsSpellKnownOrOverridesKnown` also checks `spellbook.overrides[baseID]` in the selected book.

Use `ctx.state({challenge={active={mapID=375}}})` for a start event. The legacy `challengeMode` flag only sets activity. Equipment snapshots report changed slots only. The simulator passes true for an emptied slot and false for an occupied slot.

The first `player` snapshot after startup or reset initializes health, maximum health, active power and level listeners. Later snapshots notify only when the corresponding value or active power type changes. Health reads as zero during death. Use `ctx.fire` to test repeated notifications with identical values.

On both clients, toy filter, favorite and fanfare updates reach handlers before the setter returns. Forever color override setters also deliver events immediately. Use `ctx.character({secrets={stats=true}})` to exercise restricted Forever `GetAttackPowerForStat` samples, including zero.

Compare successive `ctx.character` snapshots. Change `player.trialXP` on a trial account. For a trial or veteran account, increase `money` from below `player.restrictedAccount.maxMoney` to the cap. To simulate a completed interaction, increase `softinteract.interactions` on the same interactable GUID. Forever also reports changes between known `areaID` values on the same unit.

On Forever, an active pet battle accepts `ctx.state` chat distributions `PET_BATTLE_INFO` and `PET_BATTLE_COMBAT_LOG`. For an enabled linked guild, supply `incomingChat.distribution="GUILD_DISCORD"` with `discordInfo={userID="123",globalName="Scout",fromDiscord=true}` and message text. The simulator uses `guild.discordStreamSeparate` to choose the separate or shared guild stream.

Forever garrison snapshots use `ctx.state`. Set `garrison.architectOpen` with `architectFollowerTypeID`, `recruiter.open` with `recruiter.followerTypeID`, `shipyardNPCFollowerTypeID` or `currentTreeID` with `talentGarrisonTypeID` for the corresponding panel. Change `sites[2].invasionAvailable` for invasion notices. Match followers by ID and type. Use `durability` for repairs and cumulative `xpEarned` alongside `xp`, `level` and `quality` to preserve the gain across level changes. Update a mission's `rewardsByID` entry using the string database ID.

## Collection and service notices

Use level 9 snapshots. Include the unchanged data for any area you replace.

- In `ctx.character`, change `social.muteList` using a set such as `{Scout=true}`. With `social.clubsEnabled=true`, send `social.clubError={action=actionID,error=errorID,clubType=typeID}` using values from `Enum.ClubActionType`, `Enum.ClubErrorType` and `Enum.ClubType`.
- In `ctx.state`, set `voice.error={platformCode=-24,statusCode=Enum.VoiceChatStatusCode.ProxyConnectionTimeOut}`. Repeat an unchanged snapshot to check that the error fires once. On Forever, an explicit change to `voice.providerID` also notifies provider listeners.
- Under `ctx.state` set one-shot `tokenMarket` flags `redeemFrameShow`, `redeemGameTimeUpdated`, `redeemBalanceUpdated` or `auctionSold` to true. Use `redeemConfirmChoice=1` for a prompt and `redeemResult={result=LE_TOKEN_RESULT_SUCCESS,choiceType=1}` for a separate response. The indices must be positive integers. No transaction takes place.

Forever also compares successive snapshots in these areas.

- Start with `account.warbandScenes.entries={}` and add an entry such as `[4]={name="Camp",owned=true}`. Changing only a favorite does not announce a new scene.
- Start with `runeforge.powers={}`. Add or change a power row to refresh its information. Set `runeforge.newPowerID` to an ID present in the same snapshot to announce a learned power. An unchanged ID does not repeat the announcement.
- Change `petBattle[owner][slot]` during an open battle. Health, maximum health and XP callbacks carry the difference between snapshots. Level and pet type callbacks carry the new value. Keep `auras[].instanceID` stable while changing an aura. Add or remove an instance for application or cancellation.

## Equipment warnings and server notices

At level 9, `C_Item.EquipItemByName` leaves a refundable item or a bound tradeable item in its bag until the player accepts. Use a bag row with `equipLoc="INVTYPE_CHEST"` and either `purchase={money=5,refundSeconds=60}` or `bound=true,tradeable=true`. The warning carries destination slot 5 and, on Forever, the source item location. Use `EquipPendingItem(5)` to end the refund or trade window and equip the same item. Use `CancelPendingEquip(5)` to preserve it. The simulator checks refund eligibility first if both flags apply.

For inbound notices, use these inputs.

- Set `ctx.character({itemNotifications={overflow=true}})` for a server overflow notice. A full bag alone does not imply overflow.
- Set `ctx.state({auctions={notices={formatted={notification=Enum.AuctionHouseNotification.AuctionSold,text="Linen Cloth",auctionID=42}}}})`. The ID is optional. Other notice fields are `notification` from the same enum, `commodityWon={commodityName="Linen Cloth",commodityQuantity=2}` and `error` from `Enum.AuctionHouseError`. Include other auction data in the same snapshot. Notices do not execute transactions.
- Set `ctx.state({incomingChat={distribution="NOTIFY_CHAT_SUPPRESSED"}})` or use `ALERT_REGIONAL_CHAT_DISABLED`. Forever also accepts `CHAT_REGIONAL_SEND_FAILED` and `ALERT_AGE_VERIFICATION_RESTRICTED`. These notices take no other fields and do not change chat permissions.
- For a ghost, set `location.corpse={inInstance=true,mapID=12,x=0.25,y=0.5}` in `ctx.character`. Era also reports position changes. Set `player.skinnedHasFreeRepop` to 0 or 1 while dead or a ghost. Remove a live unanswered `player.summon` from the next player snapshot to simulate withdrawal.

## Party and service callbacks

At level 9, use consecutive `ctx.character` snapshots to exercise changes. Keep unrelated fields when replacing a snapshot.

- Add a new ID to `group.confirmations` for an invite prompt. Set `lockouts={boot=61,pending={duration=20}}` for boot and lock notices. Set `pending.enforceTime=false` for a warning. Clear with `lockouts=false`. On Forever, set `ctx.state({questSession={joined=true}})` before a valid party leader calls `C_PartyInfo.ConvertToRaid()`. Complete the prompt with `C_PartyInfo.ConfirmConvertToRaid()`.
- Set `talents={wipePending=true,masterInRange=true,wipeCost=100,wipeRespecType=0}` for a reset prompt. Edit existing `traits.configs[id]` conditions, subTrees or entries for refreshes. A partial node callback requires that all edits to the node fit the documented partial fields, such as a change to `activeRank`.
- Change `player.net.streaming` between 0 and 3. With `social.clubsEnabled=true`, start with `clubAvatars={}` in social and add `clubAvatars[Enum.ClubType.Character]={7}` for a list update.

Use `ctx.state` for explicit service notices. Set `bonusRoll.active` to true or false to toggle eligibility. Set `bonusRoll.failed=true` without a result to report failure. Set `tokenMarket={enabled=true,displayInAH=true,pollTimeSeconds=60,statusChanged=true}` to notify listeners once. Use `C_WowTokenPublic.UpdateMarketPrice()` and `C_WowTokenPublic.UpdateListedAuctionableTokens()` for the configured query responses.

Each call below delivers one notice. These calls do not run macros, write files or submit reports.

```lua
ctx.state({incomingMacro={call="UseAction()",forbidden=false}}) -- true selects FORBIDDEN
ctx.state({incomingSaveFailure="Example"})
ctx.state({incomingSystem={text="Ready",r=0,g=0.5,b=1}})
ctx.state({incomingReportResult={result=Enum.SendReportResult.GeneralError,reportType=Enum.ReportType.Chat}})
```

## Gameplay callbacks

Supply consecutive `ctx.character` snapshots for these transitions.

- Keep the nameplate slot and GUID while changing `behindCamera`. Replacing the unit or changing a forbidden plate does not send a camera event.
- Change the explicit `player.languages` list. Forever also reports added and removed language IDs. Reordering alone refreshes the menu. Use `SetChatColorNameByClass("PARTY", true)` to change class colors.
- With `social.clubsEnabled=true`, replace `social.clubsPending=true` with `social.clubs={}` or a populated list for initial loading.
- Use `gossip.codePromptID` for a code entry instead of a confirmation. Set or remove `location.maps[mapID].gossipPoi` for a map pin update. Keep the quest ID in `questgiver.current` when changing its `choices`, `rewards` or `required` rows.
- Set `bags[bagID].openRequested=true` for a held bag. A successful inbox deletion or return closes the old index. With `ctx.state`, set `auctions.disabled=true` to close a disabled auction house. An open auction house accepts `purchasedItemDeliveryDelay` and `cancelledItemDeliveryDelay` together.
- Use `pvp.battlemasterIndex` to select a `pvp.battlegrounds` row. Changes to `pvp.vehicles` update map vehicles. A `pvp.warGameInvite` expires after `timeout` seconds. Responses and replacements cancel the pending timeout. Supply `location.cemeteryListFromGossip` as a boolean with a graveyard response.

Use these level 9 fixtures on Era and Forever.

- Keep the target GUID and change `dead` to true for `PLAYER_TARGET_DIED`. During an accepted duel, supply `ctx.state({duel={outOfBounds=true}})` and then false for the field to cross back. Use `duel=false` to end the duel.
- Supply `player.vehicle=true` and `player.vehiclePitch={normalizedPitch=0.25,radians=-0.5}` through `ctx.character`. The normalized value must be between zero and one. `VehicleExit()` clears the pitch.
- Start with `player.toys={}` and then set `player.toys[itemID]=true` in another snapshot. Each new toy reports its item ID. For dig sites, replace an explicit `location.maps[mapID].digSites` list with another list. Changes across maps produce one refresh.
- A change to collected sources between two `ctx.state` snapshots with `transmog.sources` refreshes the collection once. On Forever a newly collected source marked `isCosmetic=true` also gives a cosmetic alert. Creating, renaming, editing or deleting a custom set queues an update only when the set changes. Advance the clock with `ctx.advance(0)`.
- At an open merchant, use a bag item with `bound=true`, `tradeable=true` and a sell price. The item stays on the cursor while confirmation is pending. `ClearCursor()` cancels. `SellCursorItem()` confirms the same item at the same merchant. The sale ends the trade timer. Bulk junk sales skip these items.

For a loot display, use a named record under `ctx.character({lootNotifications=...})`. These records do not grant items or change rolls.

| Record | Fields |
|---|---|
| `toast` | `typeIdentifier`, `itemLink`, `quantity`, `specID`, `sex`, `personalLootToast`, `toastMethod`, `lessAwesome`, `upgraded`, `corrupted` |
| `upgradeToast` | `itemLink`, `quantity`, `specID`, `sex`, `baseQuality`, `personalLootToast`, `lessAwesome` |
| `pvpFactionToast`, `ratedPvpRewardToast` | `typeIdentifier`, `itemLink`, `quantity`, `specID`, `sex`, `personalLootToast`, `lessAwesome` |
| `legendaryToast` | `itemLink` |

## Service refreshes

Use consecutive snapshots and retain any rows you still need. The new state is available during callbacks. These scenarios do not connect to a service.

- With `ctx.state`, change `chat.connected` from true to false and back. The disconnect sends `chat.isInitialMessage` (default false). Reconnection sends no arguments. Omitting connectivity resets the comparison. On Forever, switching `social.regionalDisabled` between booleans reports the inverse as service availability.
- With `ctx.character`, keep `social.connected = true` and the same `social.self.bnetAccountID`. Supplying a previously absent `self.customMessage` signals that the broadcast loaded. Set `social.blockLimitReached` to `"RID"` or `"CID"` to reject a new block with that reason. The block list stays unchanged.
- With clubs enabled in both character snapshots, change `social.clubs[i].members` using stable `clubId` and `memberId` values. Add a member or change its `presence`. Add a full invitation with a new `invitationId` to `social.clubInvites`. Removing a named club with `social.clubRemovalReasons[clubId]` set to a nonzero `Enum.ClubRemovedReason` reports the old name and reason. A change in effective `social.finder.enabled` signals availability only.
- Replace `guild.rewards` on the character to refresh the catalog. `RequestGuildRewards()` gives a separate reply. Change `guild.renameRequired` to receive the new boolean.
- With `ctx.state`, change `voice.inputDevices`, `voice.outputDevices` or `voice.voices` independently. Keep the same `channelID` when changing a channel name and the same `memberID` when changing a member's `isActive` flag.

## Incoming messages

Use level 9 to test receipt separately from sending. Have the addon register its event handlers and addon message prefix before the test supplies a message.

```lua
ctx.state({ incomingChat = { distribution = "WHISPER", name = "Scout", guid = "Player-1-2",
    lineID = 91, text = "Ready" } })
ctx.eq(C_ChatInfo.GetChatLineText(91), "Ready", "received line")
ctx.state({ incomingAddon = { prefix = "MYADDON", distribution = "PARTY",
    sender = "Scout-Realm", text = "ready" } })
```

For additional server lines use the following `distribution` values. Supply the received text explicitly. The fixture does not generate server replies.

- For `CHANNEL_JOIN`, `CHANNEL_LEAVE`, `CHANNEL_NOTICE` and `CHANNEL_NOTICE_USER`, set `channel` to an active channel name. Join and leave accept empty text. Send notice codes in `text`. Only `CHANNEL_NOTICE` permits omitted sender fields among these four. Use `playerName2` for a second user. These messages do not edit the roster.
- Use `ACHIEVEMENT` and `VOICE_TEXT` with a sender name and GUID. `PING` also needs an enabled ping system. The default is enabled on Forever and disabled on Era.
- Use `BN_INLINE_TOAST_BROADCAST_INFORM` or `BN_WHISPER_PLAYER_OFFLINE` with a name and positive `bnSenderID`.
- Sender fields are optional for `FILTERED`, `IGNORED`, `PET_INFO`, `RESTRICTED` and `TARGETICONS`. Forever also accepts `GUILD_ITEM_LOOTED` while in a guild.
- On Forever, set `leavePrevented = true` on a joined row in `ctx.character({ channels = ... })`. Calling `LeaveChannelByName` then emits `CHAT_MSG_CHANNEL_LEAVE_PREVENTED(channelName)` and keeps the channel joined. This callback has no chat line ID.
- Player and creature messages use `name` and `guid`. Supported values include `TEXT_EMOTE`, `WHISPER_INFORM`, `AFK`, `DND`, `MONSTER_SAY`, `MONSTER_YELL`, `MONSTER_PARTY`, `MONSTER_EMOTE`, `MONSTER_WHISPER`, `RAID_BOSS_EMOTE` and `RAID_BOSS_WHISPER`. Optional `playerName2` supplies the fifth argument.
- `COMMUNITIES_CHANNEL` requires an active channel with `clubId` and `streamId`. `GUILD_ACHIEVEMENT` requires guild membership.
- `BN`, `BN_INLINE_TOAST_ALERT`, `BN_INLINE_TOAST_BROADCAST`, `BN_WHISPER` and `BN_WHISPER_INFORM` require a name and positive integer `bnSenderID`. The GUID is optional.
- Sender fields are optional for `LOOT`, `MONEY`, `CURRENCY`, `SKILL`, `TRADESKILLS`, `COMBAT_HONOR_GAIN`, `COMBAT_FACTION_CHANGE`, `COMBAT_XP_GAIN`, `COMBAT_MISC_INFO`, `BG_SYSTEM_ALLIANCE`, `BG_SYSTEM_HORDE` and `BG_SYSTEM_NEUTRAL`.

Each chat line needs a unique positive integer ID. The event handler can read the original line before display filters change what appears in chat. Accepted lines survive reload without another delivery. Use `SAY`, `YELL`, `EMOTE`, `WHISPER`, `GUILD`, `OFFICER`, `CHANNEL`, `GROUP` or `RAID_WARNING`. Optional fields are `language` and `languageID`. Guild messages need a guild. For `CHANNEL`, supply the name in `channel` and join that channel in the fixture. For `GROUP`, give the sender a matching GUID in the group roster. Roster type, category and leadership select the party, raid or instance chat event. A raid warning requires a leader or assistant.

Addon messages require a registered prefix of 1–16 bytes, a sender and text of up to 255 bytes. Use `PARTY`, `RAID`, `INSTANCE_CHAT`, `GUILD`, `OFFICER` or `WHISPER`. You can supply `target` and `instanceID`. Set `logged = true` for `CHAT_MSG_ADDON_LOGGED` instead of `CHAT_MSG_ADDON`. A whisper defaults its target to the sender. Other messages default to an empty target. The fixture assumes server delivery and checks the local subscription. Outbound calls remain available through `ctx.sent()` and `ctx.addonSent()` and never loop back.

For an incoming Battle.net addon whisper, set `distribution = "WHISPER"` and a positive `senderID`. Omit `sender`, `target`, `logged` and `instanceID`. The registered prefix receives `BN_CHAT_MSG_ADDON`.

### Voice activity and profiling

With pinned Era UI source, add `commandStrings={leave="depart",syntax="Voice usage"}` to the `voice` snapshot in `ctx.state`. Call `SlashCmdList.VOICECHAT("")` to display the supplied help or `SlashCmdList.VOICECHAT("DEPART")` to deactivate an active channel. Both strings are synthetic and apply only to that callback. No slash alias is added. Without the strings, the call remains unresolved. Forever uses its own strings.

On both clients, use `ctx.character({channels={{name="Workshop",roster={{name="Scout"}}}}})` for channel silence requests. After `ChannelSetAllSilent(1,"Scout",true)`, inspect `ctx.character().silenceRequests` for the API name, canonical channel name, `memberName` and `silenceOn`. Use the local channel index or name. Display indices can differ. For `ChannelSetPartyMemberSilent("Guard-East",false)`, supply a party member named Guard with realm East. Both calls append to the same ordered list. Unknown targets remain unresolved. Reload clears the list. The simulator leaves permissions, roster state and server responses unchanged.

Supply successive `ctx.state` snapshots of `voice.channels`. Keep each `channelID` stable and identify members by `memberID` within each channel. Change `isTransmitting` on a channel or `isSpeaking` and `energy` on a member. Use false and zero to end activity. Adding or removing identified members updates the roster.

Use `ctx.character` with `player.eventCPU = { ms = 15, calls = 8 }` for aggregate event time. Frame queries sum samples in `player.functionCPU` keyed by handler, excluding `OnUpdate`. Pass true as the second argument to include child frames. These are fixture values.

Forever accepts `guild.bank.bonusDepositMoney` in copper. On Era, supply `pvp.inspect`, call `NotifyInspect` and `RequestInspectHonorData`, then advance the clock one tick. Clearing the inspection cancels pending delivery.

### Quest log rewards

At level 9, seed `ctx.character({ quests = ... })` with a quest ID, title, `rewards` and `choices`. Supply item IDs or item tables with fields such as `id`, `count`, `quality`, `usable` and `link`. Pass a quest ID for reward reads, or use the current selection. A log index can identify a header. Test with different IDs and indices to expose mix-ups. See [quest contracts](contracts.md#character-and-c_-state-models) for limits on turn-in and watches.

For a turn-in, give `questgiver.active` the same ID as the logged quest. The active record can override the rewards. Call `SelectActiveQuest(1)` and `GetQuestReward(choiceIndex)`, then `ctx.settle()` if using `delayedServer`. Set `maxStack` on items without a recorded stack limit. Set `player.level` below `player.maxLevel` to test XP. A full bag leaves the transaction open. A same-character reload keeps a completed payout and makes it visible during addon initialization.

### Secret values

On Forever a frame can answer an addon with a secret value, such as a button of Blizzard's in a frame of another addon. An addon that tests or compares it gets an error. Set `secrets = true` to find this offline (`ct.API` 11, level 9 or newer). At level 11 it is on for Forever.

```lua
ct.test("the walk skips a protected frame", { secrets = true }, function(ctx)
    local other = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(other, "IsVisible", "GetFrameLevel")
    ctx.ns.FindTopWindow() -- fails when it runs "if child:IsVisible() then" without a check
end)
```

- **`ctx.secretAnswers(frame, ...)`** names the methods that answer the addon and the test with a secret value from now on. Without a name it takes all that can. `false` ends it. The simulator and Blizzard's own code still read the plain answer.
- **Methods.** `IsShown`, `IsVisible`, `GetFrameLevel`, `GetFrameStrata`, `GetParent`, `GetChildren`, `GetNumChildren`, `GetRegions`, `GetNumRegions`, `GetAlpha`, `GetEffectiveAlpha`, `GetScale`, `GetEffectiveScale`, `GetID`, `IsToplevel`, `GetAttribute`, `GetName`, `GetObjectType`, `IsObjectType`, `HasScript`, `IsForbidden`, `IsProtected`, `CanChangeProtectedState` and `IsAnchoringRestricted`.
- **What fails.** A boolean test on a secret boolean (`if`, `elseif`, `while`, `until`, `not`, `and`, `or`), a comparison (`==` and `~=` too), arithmetic, `#`, an index, a call and the use as the key of a stored table field. A secret number, text or table counts as true in a boolean test, and a secret nil as false. `type` gives the real type. Joining a secret text or number with `..`, `string.format`, `string.join` or `strjoin` is allowed and gives a secret. This also applies to the secrets of `ctx.character({ secrets = ... })`.
- **Units.** `ctx.character({ secrets = { identity = true } })` hides the identity of the same units anywhere, also at levels 9 and 10. `identity = false` keeps it readable in a dungeon. A function that has no answer still gives `nil`. In a chain such as `targettarget`, one hidden unit hides the answer. Blizzard's documentation of the unit functions gives the rule. Only `UnitGUID` and `UnitName` of a nameplate in a dungeon were seen in the game. Raids follow the documentation. Battlegrounds stay readable, because no source says otherwise. `UnitClass` hides only the localized name. `UnitTokenFromGUID`, `UnitNameFromGUID`, `UnitClassFromGUID` and `GetPlayerInfoByGUID` take a secret GUID and answer with a secret. The simulator still shows the plain name in tooltips, the combat log, `UNIT_DIED` and `PARTY_KILL`.
- **Era** has no secret answers of frames. Pass `secrets = true` in the test options on dual-client tests so `ctx.secretAnswers` changes nothing on Era and returns `false` (at level 11, `secrets` defaults to `true` on Forever and `false` on Era, so calling `ctx.secretAnswers` without `secrets = true` raises on Era).
- **Limits.** The check goes into the addon's Lua files, XML scripts and `loadstring` text, not into the test file: use `issecretvalue` in a test. A setter such as `SetAlpha` or `SetShown` does not follow the game's rules for a secret argument (#1178). A function that ends in `return frame:IsVisible()` takes the answer of its own caller. Only the text of the boolean error is the game's own.

### Level 11

Level 11 is level 10 with three changes. `ct test` uses it for every test that names no level. Declare it in the offline block of a plan (`level: 11`). A test that passes at level 10 also passes here, unless the addon reads an answer before the server gave it, or uses a hidden identity. If another test fails only at level 11, [report it](troubleshooting.md): that is a fault of the simulator.

- **The server replies later.** Each test has `server = true`. A request such as `BuyMerchantItem` changes nothing until its reply comes, 0.1 seconds later. An addon that reads the money or the bags right after the request fails. Let it wait for the event. Set the `server` option for another delay, and use `ctx.server.plan` for a failure or a lost reply.
- **A dungeon hides who a unit is (Forever).** With `instance = { type = "party" }` or `"raid"` in `ctx.character`, `UnitGUID`, `UnitName` and the other identity functions give the addon a secret value for a unit that no player controls and that is not in the group: a nameplate, the target, the mouseover. The operations of [Secret values](#secret-values) fail without the option. `secrets = false` in the options of a test turns this off.
- **The report names what Blizzard's windows assume.** Blizzard's code can ask for a value that nobody recorded. An example is the character window that reads `UnitStat`. Your addon cannot help that, so it does not lower the score. The report names the answer, and `windowAnswers` in the JSON report lists it as `blizzard.<name>`, or `login.<name>` during the login. So a check of what a window shows can rest on an assumed answer. It counts when your addon or your test makes the call or calls the Blizzard function that makes it, and in most cases when the simulator cannot tell who asked. A value that a Blizzard window hands to a hook or a callback of your addon does not count, as at level 10. Set it in a test of such a hook. Then `chosenDefaults` has it, and the client gets PARTIAL at most. Set such a value with the `clientState` option of the test, which works before the login. A value of the simulated character, such as the power bar of `PlayerFrame`, is not in this list: set it with `ctx.character`.
- **Windows that read a value nobody recorded.** On WoW Forever, entering the world makes Blizzard's code ask `C_AdventureJournal.CanBeShown` and `C_PetJournal.GetNumPets`. No recording holds their answers. The report names them, and the score stays. If your test checks a window that uses them, set them with the option `clientState = { adventureJournal = { canBeShown = false }, petJournal = {} }` of the test, or with `ctx.state`. Classic Era does not have these areas. A frame method without a return value, such as `Minimap:UpdateBlips`, does not count.
- **Answers without a recording.** Your addon can ask for a game rule, an area or a cooldown viewer entry that no recording holds and the test does not set. The answer then goes into `chosenDefaults`. Set it with `ctx.state`, such as `gameRules = { [93] = 2 }`. `areas = { [999999] = false }` says that the area does not exist, and a `cooldownViewer` table is the whole list. A recorded rule also answers `GetGameRuleAsFloat(rule, decimalPlaces)`: 0 stays 0, and another value is divided and counts as assumed.

A reply that follows a server rule goes into `chosenDefaults` as `serverRules.<request>`. The report says that the rules come from documents and emulators, not from a reading of the game. So a test that uses the server gets PARTIAL at most. A function without a stored reading is not an assumed answer by itself: the [evidence list](../tools/clients/evidence.tsv) names those.

**Queries of Blizzard's auction window.** The window searches and loads its lists by itself. Such a query does not lower the score while your addon and your test use no auction data. The report names it under `windowAnswers` and says that only Blizzard's own window asked. It counts as `serverRules.auctionquery` again in a test where one of these happens:

- Your addon or your test calls an auction function other than `CloseAuctionHouse` and `C_AuctionHouse.MakeItemKey`.
- An item tooltip shows a row of the window, because addons read such tooltips in a hook.
- Your addon or your test handles an event of the answer, such as `AUCTION_ITEM_LIST_UPDATE` or `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`, also through `EventRegistry`. The events that open and close the auction house do not count.
- Your test plans a query with `ctx.server.plan`, reads `ctx.server.log()` or calls `ctx.state()` without a value.

A reload does not reset this. A post, a bid and a purchase always count, also from Blizzard's buttons. At level 10 and lower every query counts.

The runner does not notice a check that reads the text or the rows of Blizzard's window. It also does not notice a hook on a function of that window, such as `AuctionFrameBrowse_Update`, when the hook calls no auction function. Do not use such a check as evidence.

### Shared server

At level 9 and above, the option `server = true` sends requests to a server that has its own state. A reply comes later, on the clock of the test. Use it to test an addon that must not trust its first request. It answers the requests in the table below. Other requests work as before.

```lua
ct.test("a sold-out item costs nothing", { server = { delay = 0.4 } }, function(ctx)
    ctx.character({ money = 100, bags = { [0] = { size = 16, slots = {} } },
        merchant = { name = "Test vendor", items = { { id = 42, name = "Test arrow", price = 10, numAvailable = 1 } } } })
    BuyMerchantItem(1)
    ctx.server.act("Other", "buy", { item = 42 }) -- another player is faster
    ctx.settle()
    ctx.eq(GetMoney(), 100, "money after a purchase that failed")
    ctx.eq(ctx.server.log()[1].result, "sold-out", "the server's answer")
end)
```

- **Options.** `delay` is the time from request to reply in seconds, or `{ least, most }`. The default is 0.1. `seed` is a whole number that sets the delays of a range, so each run is equal. `limits = { buy = { count = 1, seconds = 5 } }` makes the server ignore requests above that rate.
- **`ctx.advance(seconds)`** moves the clock and delivers the replies that are due. **`ctx.settle()`** delivers all of them at once.
- **`ctx.server.plan("buy", plan)`** changes the next request. `{ fail = "cannot-store" }` forces that failure. `{ drop = true }` loses the reply after the server did its work. `{ delay = 4 }` makes one reply late, so a later one can overtake it. `{ order = "money-late" }` picks a recorded order of the events. Each call covers one request.
- **`ctx.server.orders("questreward")`** lists the recorded orders of a flow on this client, the default first. Each has `name`, `events`, `build`, `from` and `kind` (`game` or `earlier build`). Run your test once for each name, because the game does not promise one order.
- **`ctx.server.act(name, "buy", { item = id, count = n })`** is a purchase by another player from the vendor you opened last. Add `vendor` for another one. It returns the result. Your client hears nothing of it.
- **`ctx.server.happen("death", { by = "creature" })`** starts what the server alone starts. `by = "player"` costs no durability. Plan its order with `ctx.server.plan("death", { order = "dead-twice-584ms" })`: one death can send `PLAYER_DEAD` twice, so do not count deaths by the event.
- **Casts.** `CastSpellByID` and the action buttons ask the server. An instant cast is `cast`. A cast with a cast time is `caststart`, then `castend` after the cast time. Give the spell `castTime` in ms and `cooldown` in seconds. At level 10 and up, a spell without `castTime` takes the published cast time, so set `castTime = 0` for an instant cast. Give the player `power` and `spellCosts`. `ctx.server.happen("interrupt", { by = guid })` interrupts the cast. The game can send `UNIT_SPELLCAST_INTERRUPTED` three or four times for one interrupt, so do not count them.
- **Kills.** `ctx.server.happen("kill", { name = "Wolf", level = 20, reputation = { [72] = 25 } })` gives the experience and the reputation of a kill. `elite = true` doubles the experience, `xp` sets it, and `upTo` is the highest rank that the kill can reach. The faction must be in the character's `reputation`. The level can be new before `PLAYER_XP_UPDATE` comes. Groups, dungeons and quest counts of a kill are not modeled.
- **What a spell needs.** Give the spell `gcd` in seconds, `needsStanding`, `outOfCombat`, `needsForm` (the index of a form) or `needsStealth`, and the server refuses the cast when the character does not fit. `needs` is the name in a text such as "Missing reagent: %s". The other refusals in the table come only from `ctx.server.plan`.
- **Damage.** A `hit` pushes a cast back: 1.0 s, then less for each hit, on Era, and 0.5 s on Forever. `castend` then logs `delayed` and runs again at the new end. A `hit` and a `swing` leave at least 1 health, so use `death` and `kill` for the end of a fight. Channels stay outside the server.
- **The server decides first.** It knows what it did before the client hears of it. So a stop can come too late for a cast that the server finished, and only one of two ways back to life counts. A press near the end of a cast is refused. The queue of WoW Forever for the last 400 ms is not modeled.
- **A reload** keeps health, power, cooldowns, auras, reputation, rest and death. The 6 minutes to the release go on. Each character has its own waits.
- **Back to life** brings half of the mana. An offer can say `mana`. Rage is gone.
- **`ctx.server.log()`** lists each request with `kind`, `by`, `args`, `result` and `state`: `sent`, `handled` (the server did it), `heard` (the client knows it), `lost` or `ignored`.
- **Failures.** `{ fail = name }` takes a name from the table. A request over the limit gets `over-limit`.

| Flow | Request | Success | Failures |
|---|---|---|---|
| `buy` | `BuyMerchantItem` | `bought` | `sold-out`, `reputation-too-low`, `bad-quantity`, `not-enough-tokens`, `not-enough-money`, `cannot-store`, `vendor-unreachable`, `not-sold-here`, `player-dead` |
| `sell` | `C_Container.UseContainerItem` at a merchant, `SellCursorItem`, `SellAllJunkItems` | `sold` | `item-gone`, `no-value`, `vendor-will-not-buy`, `vendor-unreachable` |
| `buyback` | `BuybackItem` | `bought` | `empty-slot`, `not-enough-money`, `cannot-store`, `vendor-unreachable` |
| `repair` | `RepairAllItems` with your own money | `repaired` | `nothing-to-repair`, `not-enough-money`, `vendor-unreachable` |
| `train` | `BuyTrainerService` | `learned` | `not-available`, `not-enough-money`, `not-your-trainer`, `trainer-unreachable` |
| `bankslot` | `PurchaseSlot` (Era) | `bought` | `all-owned`, `not-enough-money`, `not-a-banker` |
| `banktab` | `C_Bank.PurchaseBankTab` (Forever) | `bought` | `no-next-tab`, `not-enough-money`, `not-a-banker` |
| `mailsend` | `SendMail` | `sent` | `recipient-not-found`, `to-self`, `not-enough-money`, `wrong-faction`, `recipient-full`, `bad-attachment`, `mailbox-unreachable` |
| `mailtake` | `TakeInboxItem`, `TakeInboxMoney`, `AutoLootMailItem` | `taken` | `no-such-mail`, `not-enough-money`, `cannot-store`, `money-cap`, `mailbox-unreachable` |
| `maildelete`, `mailreturn` | `DeleteInboxItem`, `ReturnInboxItem` | `deleted`, `returned` | `no-such-mail`, `mailbox-unreachable`, and `cod-mail` for a delete |
| `loot` | `LootSlot`, `ConfirmLootSlot` | `taken` | `already-taken`, `cannot-store`, `too-far`, `not-allowed` |
| `questaccept` | `AcceptQuest` | `accepted` | `already-on`, `log-full`, `prereq`, `cannot-store`, `not-offered`, `out-of-reach` |
| `questabandon` | `AbandonQuest` | `abandoned` | `not-on-quest` |
| `questreward` | `GetQuestReward` | `rewarded` | `not-on-quest`, `not-complete`, `missing-items`, `not-enough-money`, `cannot-store`, `giver-unreachable` |
| `gossip` | `C_GossipInfo.SelectOption` | `chosen` | `bad-choice`, `code-missing`, `npc-unreachable`, and `not-enough-money` on Forever |
| `taxi` | `TakeTaxiNode` | `flying` | `busy`, `not-visited`, `not-enough-money`, `flight-master-unreachable` |
| `cast`, `caststart` | `CastSpellByID`, `CastSpellByName`, an action button | `cast`, `started` | `out-of-range`, `too-close`, `line-of-sight`, `not-facing`, `bad-target`, `target-not-dead`, `tapped`, `stronger-buff`, `nothing-to-dispel`, `no-power`, `no-combo-points`, `no-reagents`, `wrong-weapon`, `not-ready`, `cast-in-progress`, `moving`, `not-standing`, `in-combat`, `wrong-stance`, `not-stealthed`, `caster-state`, `caster-dead`, `on-taxi`, `spell-disabled`, `only-above-water`, `only-underwater`, `only-outdoors`, `only-indoors`, `stunned`, `confused`, `fleeing`, `charmed`, `silenced`, `pacified` |
| `castend` | the server, after the cast time | `cast` | `stopped`, `moving`, `line-of-sight`, `bad-target`, `no-power` |
| `interrupt` | `happen("interrupt", { by = guid })` | `interrupted` | `not-casting` |
| `hit` | `happen("hit", { damage = 10 })` | `hit` | `already-dead` |
| `swing` | `happen("swing", { damage = 10 })` | `hit` | `not-attacking`, `casting`, `not-in-range`, `not-facing`, `attack-dead`, `cannot-attack` |
| `kill` | `happen("kill", { name = "Wolf", level = 20 })` | `credited` | `not-credited` |
| `death` | `happen("death", { by = "creature" })` | `died` | `already-dead` |
| `release` | `RepopMe` | `released` | `not-dead`, `no-release` |
| `corpse` | `RetrieveCorpse` | `revived` | `not-a-ghost`, `no-corpse`, `too-soon`, `too-far`, `cannot-revive` |
| `offer` | `happen("offer", { name = "Ann", health = 40 })` | `offered` | `not-dead`, `already-offered` |
| `resurrect` | `AcceptResurrect` | `revived` | `no-offer`, `cannot-revive` |
| `healer` | `C_PlayerInteractionManager.ConfirmationInteraction` at a spirit healer | `revived` | `not-a-ghost`, `healer-unreachable`, `cannot-revive` |
| `auctionquery` | A search, a full scan, or the lists of your own listings and bids | `answered` | `auctioneer-unreachable`, `busy` (Forever) |
| `auctionpost` | `PostAuction` (Era, one request for each stack), `C_AuctionHouse.PostItem`, `PostCommodity` | `posted` | `item-not-found`, `not-enough-money`, `not-tradeable`, `price-too-high`, `bad-duration`, `restricted-account`, `auctioneer-unreachable`, `bid-above-buyout` (Era), `too-many-auctions` (Era), `busy` (Forever) |
| `auctionbid` | `PlaceAuctionBid`, `C_AuctionHouse.PlaceBid` | `bid` | `item-not-found`, `bid-own`, `higher-bid`, `bid-increment`, `not-enough-money`, `restricted-account`, `auctioneer-unreachable`, `bid-too-low` (Era), `busy` (Forever) |
| `auctioncancel` | `CancelAuction`, `C_AuctionHouse.CancelAuction` | `cancelled` | `not-yours`, `not-enough-money`, `auctioneer-unreachable`, `busy` (Forever) |
| `auctionquote` | `C_AuctionHouse.StartCommoditiesPurchase` | `quoted` | `no-quote`, `auctioneer-unreachable`, `busy` |
| `auctionbuy` | `C_AuctionHouse.ConfirmCommoditiesPurchase` | `bought` | `purchase-failed`, `auctioneer-unreachable`, `busy` |
| `auctionend` | `happen("auctionend", { auction = 5 })`: the time of a listing is over | `told` | `item-not-found` |
| `tradeask` | `InitiateTrade` | `asked` | `ignored-silently`, `you-dead`, `you-stunned`, `you-logging-out`, `no-target`, `target-busy`, `target-dead`, `target-stunned`, `target-logging-out`, `wrong-faction`, `too-far` |
| `tradeanswer` | `BeginTrade`, `CancelTrade`: the answer to a request | `answered` | `no-trade` |
| `tradeoffer` | `ClickTradeButton`, `SetTradeMoney` and the other money calls | `offered` | `no-trade`, `trade-cancelled`, `not-enough-money` |
| `tradeaccept` | `AcceptTrade`, `CancelTradeAccept`. The second accept swaps everything | `accepted` | `no-trade`, `offer-changed`, `too-far`, `not-enough-money`, `too-much-gold`, `trade-cancelled`, `no-room`, `partner-no-room`, `too-many-unique`, `partner-too-many-unique` |
| `tradeclose` | `CloseTrade` | `closed` | `no-trade` |
| `groupinvite` | `C_PartyInfo.InviteUnit` | `invited` | `no-such-player`, `wrong-faction`, `ignored`, `target-busy`, `not-leader`, `group-full`, `ignored-silently`, `not-in-instance` (Forever), `invite-restricted` (Forever) |
| `groupanswer` | `AcceptGroup`, `DeclineGroup` | `answered` | `no-invite`, `group-full` |
| `groupleave` | `LeaveParty` | `left` | `not-in-group` |
| `groupremove` | `UninviteUnit` | `removed` | `ignored-silently`, `not-in-group`, `not-leader`, `not-member` |
| `groupleader`, `groupassist`, `groupconvert`, `groupmove`, `grouploot` | `PromoteToLeader`, `PromoteToAssistant`, `DemoteAssistant` and `SetEveryoneIsAssistant`, `ConvertToRaid` and `ConvertToParty`, `SetRaidSubgroup` and `SwapRaidSubgroup`, `SetLootMethod` | `done` | `ignored-silently` |
| `groupready`, `groupreadyanswer` | `DoReadyCheck`, `ConfirmReadyCheck` | `done` | `ignored-silently` |
| `grouponline` | `act("Ann", "grouponline", { online = false })` only | `done` | `ignored-silently` |
| `guildinvite` | `C_GuildInfo.Invite`, `GuildInvite` | `invited` | `not-in-guild`, `target-not-found`, `ignored`, `not-allied`, `target-in-guild`, `target-already-invited`, `no-permission`, `ignored-silently` |
| `guildanswer` | `AcceptGuild`, `DeclineGuild` | `answered` | `not-in-guild`, `ignored-silently` |
| `guildleave` | `C_GuildInfo.Leave` | `left` | `not-in-guild`, `leader-cannot-leave`, `ignored-silently` |
| `guildremove` | `C_GuildInfo.Uninvite`, `C_GuildInfo.RemoveFromGuild` | `removed` | `not-in-guild`, `no-permission`, `not-a-member`, `target-is-leader`, `rank-too-high`, `ignored-silently` |
| `guildrank` | `C_GuildInfo.Promote`, `C_GuildInfo.Demote`, `C_GuildInfo.SetGuildRankOrder` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `self-target`, `rank-too-high`, `rank-too-low`, `ignored-silently` |
| `guildleader` | `C_GuildInfo.SetLeader` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `ignored-silently` |
| `guilddisband` | `C_GuildInfo.Disband` | `disbanded` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildmotd`, `guildinfo` | `C_GuildInfo.SetMOTD`, `C_GuildInfo.SetInfoText` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildnote` | `C_GuildInfo.SetNote` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `ignored-silently` |
| `guildranks` | `GuildControlAddRank`, `GuildControlDelRank`, `GuildControlSaveRank`, `GuildControlShiftRankUp`, `GuildControlShiftRankDown` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildtakeover` | `ReplaceGuildMaster` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildroster` | `C_GuildInfo.GuildRoster` | `done` | `not-in-guild`, `ignored-silently` |
| `guildonline` | `act("Ann", "guildonline", { online = false })` only | `done` | `not-in-guild`, `ignored-silently` |
| `chatsend` | `SendChatMessage` | `sent` | `muted`, `player-not-found`, `wrong-faction`, `ignored`, `not-member`, `ignored-silently` |
| `chataddon` | `C_ChatInfo.SendAddonMessage`, `SendAddonMessageLogged` | `sent` | `muted`, `player-not-found`, `not-member`, `ignored-silently` |
| `chatjoin` | `JoinPermanentChannel`, `JoinTemporaryChannel`, `JoinChannelByName` | `joined` | `invalid-name`, `already-member`, `banned`, `wrong-password`, `ignored-silently` |
| `chatleave` | `LeaveChannelByName` | `left` | `not-member`, `ignored-silently` |
| `chatmod` | `ChannelKick`, `ChannelBan`, `ChannelUnban`, `ChannelInvite`, `ChannelModerator`, `ChannelUnmoderator`, `SetChannelOwner`, `SetChannelPassword`, `ChannelToggleAnnouncements` | `done` | `not-member`, `not-moderator`, `not-owner`, `target-not-found`, `not-banned`, `already-member`, `target-banned`, `ignored-silently` |
| `finderlist` | `C_LFGList.CreateListing`, `C_LFGList.UpdateListing` | `listed` | `no-listing`, `ignored-silently` |
| `finderremove` | `C_LFGList.RemoveListing` | `removed` | `no-listing`, `ignored-silently` |
| `finderend` | `happen("finderend", { reason = "timeout" })`: the server ends the listing (or `"full"`) | `removed` | `no-listing`, `ignored-silently` |
| `findersearch` | `C_LFGList.Search` | `found` | `failed`, `ignored-silently` |
| `bgjoin` | `C_PvP.JoinBattlefield` | `queued` | `unknown-battleground`, `in-battleground`, `no-bracket`, `deserter`, `already-queued`, `queues-full`, `not-in-group`, `not-leader` (Forever), `group-too-large`, `member-offline`, `mixed-levels`, `member-queued`, `member-deserter`, `member-queues-full`, `ignored-silently` |
| `bginvite` | `happen("bginvite", { slot = 1, seconds = 60 })`: the battleground is ready | `invited` | `not-queued`, `ignored-silently` |
| `bgexpire` | `happen("bgexpire", { slot = 1 })`, or the time to answer is over | `removed` | `not-invited`, `ignored-silently` |
| `bgenter` | `AcceptBattlefieldPort(1, true)` | `entered` | `not-queued`, `no-invitation`, `expired`, `deserter`, `level-too-high`, `ignored-silently` |
| `bgleave` | `AcceptBattlefieldPort(1, false)` | `left` | `not-queued`, `ignored-silently` |
| `bgexit` | `LeaveBattlefield` | `left` | `not-in-battleground`, `in-combat`, `ignored-silently` |
| `duelask` | `StartDuel` | `asked` | `bad-target`, `out-of-range`, `target-dueling`, `already-dueling`, `no-dueling-here`, `ignored-silently` |
| `duelanswer` | `AcceptDuel` | `accepted` | `no-duel`, `own-challenge`, `already-started`, `ignored-silently` |
| `duelcancel` | `CancelDuel`, `ForfeitDuel` | `ended` | `no-duel`, `ignored-silently` |
| `duelend` | `happen("duelend", { winner = "Ann", fled = true })` | `ended` | `no-duel`, `ignored-silently` |
| `duelrange` | `happen("duelrange", { out = true })`: your player leaves the duel area, or comes back | `told` | `no-duel`, `ignored-silently` |
| `summon` | `happen("summon", { by = "Ann", area = "Orgrimmar" })` | `offered` | `ignored-silently` |
| `summonanswer` | `C_SummonInfo.ConfirmSummon`, `C_SummonInfo.CancelSummon` | `answered` | `no-summon`, `expired`, `player-dead`, `in-combat`, `ignored-silently` |
| `summonarrive` | The arrival after a summon | `arrived` | `ignored-silently` |

- **Groups.** The other members are yours to play. After `C_PartyInfo.InviteUnit("Ann")`, `ctx.server.act("Ann", "groupanswer", { answer = "yes", unit = { name = "Ann", class = "MAGE", level = 12 } })` joins (or `no`). `act("Ann", "groupinvite", { members = { "Ben" } })` invites your player to Ann's group, and `raid = true` makes it a raid. `act("Ann", "groupleave")`, `groupremove`, `groupleader` and `groupready` do the rest. Without a `name` they mean your player.
- **What you hear when your group ends.** On Forever the roster is empty first, and the line with `CANCEL_SUMMON` comes 150 ms later. `ctx.server.plan("groupleave", { order = "line-first" })` chooses the other recorded order. Era has no recording.
- **The server keeps the group.** A member who left can still be in the client's roster until the answer comes. A group set with `ctx.character({ group = ... })` is known to the server, and a new one replaces it.
- **Not modeled in a group:** the lead does not pass on after a time offline, an invitation has no time limit, battleground groups have no rules of their own, and `READY_CHECK_CONFIRM` comes once for a raid member of your subgroup.
- **Guilds.** Set the guild of your player with `ctx.character({ guild = ... })`. `act("Ann", "guildinvite", { guild = { name = "Club", ranks = { "Master", "Officer", "Member" } } })` invites a player without a guild. After `C_GuildInfo.Invite("Eve")`, `act("Eve", "guildanswer", { answer = "no" })` answers. `act("Ann", "guildremove")`, `guildrank` with `step = "up"` or `"down"`, and `guildleader` do the rest. Without a `name` they mean your player. Without `members` the guild has its leader and your player, and without `ranks` the five default ranks.
- **Rights in a guild.** For your player they are the fields of the guild, such as `canInvite`. Another member has every right on the first two ranks and none below. After a change of rank the same holds for your player.
- **A guild or group that the test sets** with `ctx.character` replaces the one on the server. Requests and answers of the old one are dropped.
- **Not modeled in a guild:** charters, the bank, the event log, the limit on roster requests, and rights that differ from rank to rank. A new name of the guild is the old model's, without a request. No recording of a guild exists, so every order of events is assumed.
- **Trade.** The other player is yours to play, and nothing answers by itself. Give the unit `player = true`, call `InitiateTrade`, then `ctx.server.act("Ann", "tradeanswer", { answer = "yes" })` (or `no`, `busy`, `ignore`). `act("Ann", "tradeask")` asks your player. `act("Ann", "tradeoffer", { slot = 1, item = { id = 50, name = "Ore", count = 3 }, money = 70 })` changes an offer, and `item = false` takes an item back. `tradeaccept` (`{ accept = false }` takes it back) and `tradeclose` do the rest.
- **What each side of a trade hears.** The one who accepts first does not hear of both accepts. On Forever `TRADE_CLOSED` comes twice and the money later. `ctx.server.plan("tradeaccept", { order = "accepted-first" })` and `plan("tradeclose", { order = "closed-first" })` choose a recorded order. When the partner closes, `closed-first` is the default. That is the assumption of the publisher, not a measurement.
- **Requests of a trade keep their order.** A planned delay of one also holds back the later ones, as on one connection. The checks also apply to the partner: Ann cannot accept or ask from too far away, or offer a bound item in slots 1 to 6. A trade set with `ctx.character({ trade = ... })` is known to the server too.
- **Not modeled in a trade:** a walk out of range closes no window, the 60 seconds of the request, spells on the seventh slot, unique items (plan `too-many-unique`), an offered stack that grows, and the lock on an offered item.
- **Auction house.** `ctx.state({ auctions = { open = true, rows = {...} } })` fills the house, and `owner`, `bidder` (Era) or `owned`, `bids` (Forever) are your own rows. From the first request the server keeps the house. A list on the screen is the last answer, so it can be out of date. Set the lists again to start a new house.
- **Other buyers.** `ctx.server.act("Ann", "auctionbid", { item = 7, price = 150 })` bids. Without `price` it buys out. Name the listing with `auction` (its ID) or `item`. On Forever `act("Ann", "auctionbuy", { item = 8, count = 5 })` buys goods. The bid rules are the same for every player. Your client hears of it only when it led or owns the listing.
- **Auction mail.** A won, expired or cancelled item and the money of a lost bid come to the mailbox. The money of a sale comes an hour later: `ctx.advance(3601)`. Letters for another character of the account wait until the test logs that character in.
- **Waits of the auction house.** Era lets one search go every 0.3 s and a full scan every 15 minutes. Forever sends one message at a time and is ready 0.3 s after the answer, so call `ctx.settle()` and then `ctx.advance(0.3)`. A new search replaces a search that waits. The 101st request in a minute gets `busy`. A full scan is not counted. After a lost answer Forever stays busy, and an Era post stays open, until the window closes.
- **Deposit.** Set `deposits` for exact prices. Without them the deposit is 5% (`depositRate`) of the vendor price for each 2 hours.
- **Not modeled in the auction house:** the item stays unlocked in the bag until the answer, listings do not end by themselves, and the letters of other players are not kept.

- **Gossip.** Give an option `opens` with the state it leads to, as `ctx.character` takes it: `{ gossipOptionID = 5, name = "Shop", opens = { merchant = {...} } }`. The window opens with the reply. `coded = true` needs a code, and `cost` is money on Forever.
- **Quests.** A turn-in needs the quest in `quests`, not only at the giver. Its objectives must be done.
- **A lost or limited mail request** keeps the mailbox busy until a reload.
- **Not modeled:** the gold limit, and the buy-back list after the merchant window closes.
- **Chat.** A line comes back to its sender as an event: `SendChatMessage("Hi", "PARTY")` gives `CHAT_MSG_PARTY`, and a whisper gives `CHAT_MSG_WHISPER_INFORM`. `ctx.server.act("Ann", "chatsend", { type = "WHISPER", text = "Hello" })` lets another player speak. The types are `SAY` (the default), `YELL`, `EMOTE`, `WHISPER`, `PARTY`, `RAID`, `RAID_WARNING`, `INSTANCE_CHAT`, `GUILD`, `OFFICER` and `CHANNEL` with `target = "Club"`.
- **Who can be whispered.** Any name is a player who is online, unless your unit, group or guild member of that name is offline. `ctx.server.plan("chatsend", { fail = "player-not-found" })` forces the refusal, and `"ignored"` is a target who ignores you. A target unit with `afk` or `dnd` answers by itself.
- **Quick lines.** After 11 lines on Era and 10 on Forever, each within a second of the one before, the player is muted for 10 seconds.
- **Addon messages** arrive too, for a registered prefix. Lift the restriction first with `ctx.state({ chat = { addonRestricted = false } })`. A message to the group or guild also comes back to you. `act("Ann", "chataddon", { prefix = "MyAddon", text = "v2" })` sends one from another player. Each prefix has 10 messages and gets one more each second, then the result is `AddonMessageThrottle`. A whisper outside an instance does not count.
- **Channels.** `act("Ann", "chatjoin", { channel = "Club", password = "x" })` makes a channel of another player. `act("Ann", "chatmod", { channel = "Club", what = "kick" })` acts on your player, or on `name`. `what` is `kick`, `ban`, `unban`, `invite`, `owner`, `moderator`, `unmoderator`, `password` or `announce`. A channel set with `ctx.character({ channels = ... })` replaces the one that the server knew. `ctx.quit()` leaves the channels of `JoinTemporaryChannel`, and a reload keeps them.
- **Not modeled in chat:** the click that the game wants for `SAY`, `YELL` and `CHANNEL`, languages, distance, Battle.net, communities, voice, trial accounts and the flood limit of addon messages. A 1.12 server refuses a line outside your subgroup in a raid, and so does this one.
- **Group finder.** `act("Ann", "finderlist", { activities = { 7 }, name = "Go", members = 2 })` lists another player, and `act("Ann", "finderremove")` takes it back. A search finds it when its activity is in `lfg.activities` with the category of the search. `otherFaction = true` needs a search across factions. The rows of `lfg.results` are the test's and stay. A full group ends your listing by itself.
- **Battlegrounds.** Fill `pvp.battlegrounds`, join, then `happen("bginvite")`. The invitation ends after 80 seconds on Era and 90 on Forever, or after `seconds`. Entering changes the instance and the map. Leaving before the end gives Deserter for 15 minutes. With `mapID` the player also gets the map of the battleground. A reload or a logout keeps the match and a reload keeps the queue.
- **Duels.** `act("Ann", "duelask")` challenges your player, and `act("Ann", "duelanswer")` accepts your challenge. The fight starts 3 seconds later. End it with `happen("duelend", ...)`. Ten seconds out of the area, a death by someone else or a far summon also ends it. `ctx.server.plan("duelask", { fail = "out-of-range" })` forces the range check.
- **Summons.** `location` is the place of the arrival, as `ctx.character` takes it. `far = false` is a summon within one zone, such as from Durotar to Orgrimmar. Then the world does not load again. After the confirmation a far summon takes 2.9 seconds and a near one 0.6 seconds, as recorded on Forever. Era uses the same times without a recording. An offer ends after 120 seconds, or after `seconds`.
- **Not modeled here:** the end of combat with a duel, group members of the other faction, the queues and Deserter of the other members, applicants, roles, matches and scores of a battleground, wait times, the position of players in a duel, and the range and line of sight of the summoner.
- **`buy`, `auctionbid`, `auctionbuy`, the trade flows, the group flows, the guild flows, the chat flows, `finderlist`, `finderremove`, `duelask`, `duelanswer` and `duelcancel` can be shared** with another player through `ctx.server.act`.
- **Limited stock** belongs to the vendor (its `guid` or `name`), not to the window. Vendors without either share one stock, so name them. Set `numAvailable`, and `restock` in seconds to fill it again.
- A request has no timeout, and closing the window does not cancel it. The same request twice is two purchases. A reload, a logout or a change of character does not stop a request that is on its way, and each character keeps what it bought.
- Money and items change in the order the server handled the requests. An item without room in the bags waits until there is some.
- After a lost reply or a request over the limit, a dragged merchant item stays on the cursor.
- After a lost reply, `ctx.reload()` shows the true money and items. So does the next reply, or any other trade with the server.

The rules come from [sheets in plain words](https://github.com/NullStatBonus/wow-checkthat/tree/main/tools/server-rules), not from recordings of the live game. So a test that uses them cannot raise confidence above PARTIAL.

#### Order of the events

The order, the waits and the repeats of the events come from recordings where there is one:

| Client | Flows with recorded orders |
|---|---|
| WoW Forever | `cast`, `caststart`, `castend`, `interrupt`, `hit`, `kill`, `death`, `release`, `corpse`, `buy`, `sell`, `buyback`, `repair`, `train`, `mailtake`, `mailsend`, `questaccept`, `questreward`, `loot`, `taxi`, `groupinvite`, `groupleave`, `groupremove`, `summonarrive`, `tradeaccept`, `tradeclose` |
| Classic Era | `cast`, `kill`, `death`, `release`, `corpse`, `buy`, `sell`, `buyback`, `repair`, `train`, `questaccept`, `questreward`, `loot` |

```lua
for _, order in ipairs({ "experience-late", "removed-first" }) do
    ct.test("counts a turn-in once: " .. order, { level = 9, server = true }, function(ctx)
        -- give the player the quest, then:
        ctx.server.plan("questreward", { order = order })
    end)
end
```

- Events of one reply can come more than 200 ms apart. After a purchase on Era, the money and the item come 0.4 s after the loot message. `ctx.advance(seconds)` stops between them. `ctx.settle()` delivers all of them.
- **State in a callback is inferred.** Money, items, experience and the quest log change right before the first event that tells of them. In `mailtake`, `MAIL_SUCCESS` comes while the item is not in the bags yet. No recording read the game's functions between the events, so `state` is `inferred` in `ctx.server.orders`.
- Money comes as a total. A later reply that brings money also brings the money that an earlier reply still waits for, and `PLAYER_MONEY` fires once.
- `frames` is `recorded` when the source numbered its frames, and `inferred` when it gives times only.
- A change of the backpack sends `BAG_UPDATE` for bag 0 and then for container -1 (Era: -2). The other bags send one.
- After `RepopMe()` the ghost is at a graveyard. `RetrieveCorpse()` answers `too-far` until your test places the player: `ctx.character({ location = { corpse = { inRange = true } } })`.
- A failed request, a lost reply and a flow without a recording use an assumed order.

### Settings and map providers

At level 9, register an addon setting against a saved table or use a proxy getter and setter. A missing key receives the default. A stored `false` stays false. Check both `Settings.GetValue(key)` and the saved value when a setting has `Settings.CommitFlag.Apply`. Call `setting:Commit()` to save a pending value or `setting:Revert()` to discard it. A forced `Settings.SetValue(key, value, true)` applies immediately. Equal writes still notify registered owners. Use the callback handle’s `Unregister()` to stop one listener.

At level 9, `Settings.OpenToCategory(category:GetID())` shows `SettingsPanel`, as in the game. Call `ctx.advance(0.1)`, then read the rows with `SettingsPanel.Container.SettingsList.ScrollBox:ForEachFrame(fn)` and click them with `ctx.click(row.Checkbox)`. The rows exist only while they are in view, so scroll a long page first: `ScrollBox:ScrollToEnd()` or `OpenToCategory(id, "Setting name")`. A canvas category shows your own frame. Its `OnShow` runs only if the frame was hidden before, so call `frame:Hide()` when you create it. The panel’s Game tab lists the names of the game’s own pages, which have no rows here. Close with `ctx.click(SettingsPanel.CloseButton)` or `HideUIPanel(SettingsPanel)`. Older versions kept the panel hidden. A test that expects a hidden panel after `OpenToCategory` now fails.

For a map overlay, supply a virtual XML pin template with `mixin="MapCanvasPinMixin"`. Set the test canvas size before checking coordinates. Supply zoom levels and a current scale on the scroll container for zoom tests. The simulator does not draw terrain or resolve pin collisions.

Test two providers that share an event. Call `provider:UnregisterEvent(event)` before removing one provider to keep the other subscribed. Removing a provider with pending registrations can unregister the map frame itself. Check visible effects such as pin creation and release in addition to event delivery.

### Item links

On Forever at level 9, `ctx.character({ player = { class = "ROGUE", level = 10 } })` gives generated links the recorded fields `10:1488`. Mage uses `10:1482`. Other classes keep the fallback 1482. Class and level changes preserve explicit item links.

### Item tooltip callbacks

At level 9, seed a bag or equipped item with a name and a `tooltip` list. On Forever, `SetBagItem` and `SetInventoryItem` send the name as `Enum.TooltipDataLineType.ItemName`. Extra lines default to `None`. Give a line an explicit type to test a specific handler, for example `{ left = "Soulbound", type = Enum.TooltipDataLineType.ItemBinding }`.

Register `TooltipDataProcessor` callbacks before opening the tooltip. `AllTypes` runs first. A truthy pre-call consumes the tooltip or line. Post-calls see the resulting line indices. `RefreshData()` reads the slot again. The simulator keeps the legacy item payload `data.type = "item"`. A bare item link does not generate server tooltip lines. Era uses `OnTooltipSetItem`.

Use `ctx.hover(button)` and `ctx.leave(button)` to exercise `MenuUtil.HookTooltipScripts` on a visible, mouse-enabled button. Both handlers run the tooltip callback. `MenuUtil.HideTooltipEx` ignores a previous owner after another frame takes the tooltip.

At level 9, test a named `GameTooltipTemplate` with `SetTooltipMoney`, `GameTooltip_InsertFrame` and `ClearLines`. Check row reuse and child visibility in `OnTooltipCleared`. Era also detaches the children. The simulator estimates line height from font size and models standard coin text. Pixel alignment, colorblind symbols and backdrop appearance need visual evidence.

`ChatFrameUtil.GetAuctionHouseNotificationText` formats messages with the current client's localized strings. For a sale, compare the result with `ERR_AUCTION_SOLD_S:format(link)`. Formatting a notice does not perform an auction transaction.

### Character services

Use level 9 character snapshots for these checks.

- Start travel with `ctx.character({ instance = { loading = true } })`. Supply the destination in a second `instance` snapshot or use `instance = false` for the outdoor world. The runner updates `IsPlayerInWorld()` during departure and entry. It keeps the same login session.
- Give an inspectable player a stable GUID. Call `NotifyInspect("target")` and advance time with `ctx.advance(0)`. Clearing inspection, changing the target GUID or losing range cancels delivery.
- Supply the same `group.partyGUID` across roster updates to observe group formation and departure. An accepted invitation uses the invitation GUID.
- For guild creation statistics, provide `guild.creationDate = { month, day, year }` and `guild.accountCount`. Set `guild.canReplaceMaster` for an eligible officer and supply ordered ranks and members. Confirmation promotes the player and moves the previous leader to the lowest rank.
- For subscribed action slots, change `inRange` to test range callbacks. Omit it to end the current check. Usability changes arrive in slot order. Change `pet.xp` or `pet.happiness` with a stable pet GUID to test pet updates.
- On Era, unit records accept `civilian`, `vehicleSkinType`, `ignoresVehicleComboPoints` and `shouldKnowHealth`. The health flag controls the exact-health predicate.

### Loot, interaction and playback events

At level 9, set a positive integer `loot.handle` and reuse it across
`ctx.character` snapshots to update slots in the same window. Calling
`LootSlot` on a slot with `candidates` opens the master list. Change the
candidates on the next snapshot to refresh it. Give related `lootRolls`
rows the same positive `lootHandle`. Omit the batch from the next roll
snapshot to report completion, even after a local roll choice.

Supply `player.resurrectOffer = { name = "Guide" }` while dead or a ghost
to receive a request. Open a valid `Enum.PlayerInteractionType.SpiritHealer`
interaction as a ghost for the XP loss prompt. Set `player.pendingBindLocation`
to the proposed inn name to request binding. Renaming an eligible active pet
fires `LOCALPLAYER_PET_RENAMED` before the call returns.

Use `cinematic = { movieID = 1 }` to start a movie and `cinematic = false`
to stop it. To simulate natural sound completion, pass the handle returned
by `PlaySound` in `sounds = { finishHandle = handle }`. Only active sounds
started with the fourth argument set to true report completion.

### Soft targets and confirmations

At level 9, pass unit records with a name and GUID to `ctx.character` under
`softenemy`, `softfriend` or `softinteract`. Use `false` to clear one.
Only identity changes trigger soft target events. Interaction changes include
the old and new GUIDs. Missing endpoints are nil. Forever hides present GUIDs
when `secrets.identity` is true. For a tracked unit or group member, supply
`distance` on both updates to simulate crossing the 250-yard boundary.
Exactly 250 yards counts as outside. Change `player.maxLevel` to signal a cap change.

Add `confirmation = { id = 1, text = "Train?", cost = 5 }` to an open
`gossip` fixture. Cost is in copper. Omit the prompt on the next open snapshot
to simulate cancellation. Closing gossip uses the normal close event.
Mail drafts notify listeners when their COD amount changes, including on clear.

### Match, pet and sound fixtures

Use `ctx.character` with `instance = { type = "pvp", instanceID = 489, startTimer = { remaining = 20, total = 60 } }` to enter a timed battleground. Remove the timer to stop it. Starting an encounter cancels an active party countdown. Set `visible` on a `pvp.arena` row to show or hide an opponent. Removing that row clears its token.

For an eligible neutral Era player, call `NeutralPlayerSelectFaction(1)` for Horde or `NeutralPlayerSelectFaction(2)` for Alliance. Read the latest ID at `ctx.character().player.factionRequest`. The request leaves the player neutral. Supply a new player snapshot for the result. Replacing the player or reloading clears the request.

On Era, set `pvp.honor.enabled` for honor availability. Change `player.honor` between two nonnegative integers for the same player while honor is enabled to send `HONOR_XP_UPDATE` with `"player"`. An eligible neutral player (`faction="Neutral", canSelectFaction=true`) who changes to Alliance or Horde sends `NEUTRAL_FACTION_SELECT_RESULT` with true. These snapshots leave the selection UI closed. Supply the challenger's `name`, `guid` and `level` in `ctx.state({ duel = ... })`. To test a pet reset, set `pet.unlearnPending`, `pet.unlearnCost`, `talents.masterInRange` and enough money. On Forever, use the `PET_DEFENSIVEASSIST` pet action token.

Set `sounds.entryCounts[kitID]` in `ctx.character` to supply the number of entries in a sound kit. Unknown kits return nil.

### Gear, flyouts and player choices

To test the Forever choice panel at level 9, first call `C_AddOns.LoadAddOn("Blizzard_PlayerChoice")` and check its return value. A successful load publishes the frame, mixins and confirmation callbacks before `ADDON_LOADED`. Use the pinned UI source to test stock methods. Without it, many methods are stubs. An available method alone cannot verify a choice or its visual result.

At level 9, change equipped item levels to test average item level callbacks. Change `instance.groupSize` with the same explicit `instanceID` to test a group resize. To simulate learning a flyout spell, change `isKnown` from false to true on a slot with the same `spellID` under the same flyout ID.

On Forever, set `interaction.numRerolls` beside an active `interaction.choice`. A request with a positive allowance sets `interaction.rerollRequested`. Supply the next choice and remaining count in another snapshot. Set `splashScreen.canView` for menu eligibility. Acknowledging the splash sets `splashScreen.acknowledged` and preserves eligibility.

### Achievement and recipe progress

Use two `ctx.character` snapshots with `achievements.available = true` and the same numeric achievement ID. Change a criterion's `quantity` or `completed` flag to refresh progress. Set `criteriaID` when rows can move. Supply `criteriaString` for completion alerts. Keep tracked IDs in `achievements.tracked` on Era. Use `C_ContentTracking.StartTracking` on Forever. Changing `completed` to true on the achievement awards it. Set `wasEarnedByMe` on an already completed achievement to simulate personal credit after account credit.

For professions, change a personal recipe's `learned` flag from false to true while keeping its `recipeID`. Changing `tradeskill.name` while the window stays open refreshes its title.

### Combat samples and Battle.net requests

On Forever, use `ctx.character` with `stats.rangedAttackPowerByStat[index][value]` and `stats.spellCritByStat[index][value]`. Missing samples return nil. Supply `stats.glancingChanceBySkill[weaponSkill][defenseSkill]` and `stats.glancingPenaltyBySkill[weaponSkill][defenseSkill]` as fractions. An omitted weapon skill uses `stats.mainHandWeaponSkill`. Missing glancing samples return zero. Set `secrets.stats` to test restricted results.

For Era GUID lookups, set `playerGuid` on the matching game in a `social.bnet` account's `games` list. On Forever, confirming an invite request for a connected, online game records the tank, healer and damage choices in `social.gameInvites`. No network request is sent.

### Loot history and tutorial navigation

Use successive `ctx.state({ lootHistory = ... })` snapshots at level 9. On Era, keep the same roll ID, item link and player positions. Change a player's `roll` or `rollType` to refresh that row. Set `isDone = true` to complete the roll.

On Forever, use `encounters[encounterID]` with ordered drops keyed by `lootListKey`. Adding or reordering drops refreshes the encounter. Editing a drop in place refreshes that drop. Set `lootHistory = false` to clear history.

Use `FlagTutorial(id)` to build navigation history and `ResetTutorials()` to clear it. Both clients use numeric ID order. With local Forever UI source, the stock tutorial frame skips entries without pages.

### Trainer and auction queries

Set `requiredLevel` and `skillRequirement = { name = "Herbalism", rank = 50, met = false }` on a `trainer.services` row. Both requirement queries follow visible row indices. Omitted requirements return level 0 and the tuple nil, 0, true.

On Forever, set `itemKeyInfo` on an `auctions.rows` entry in `ctx.state`. `C_AuctionHouse.GetItemKeyInfo(key)` returns a copy for the matching ID, level, suffix and pet species. Passing true selects only `filteredItemKeyInfo`. Missing data returns nil.

At level 9, set `trainer.rank`, `max` and `rankModifier` in `ctx.character` for the profession rank display. Give each service an `itemLink` to test modified clicks. Service indices follow visible rows. Headers have no link.

For Era, set `auctions.subClasses[classID]` in `ctx.state` to an ordered list of IDs. Set `auctions.sell.itemID`, `sell.count` and `deposits[itemID][duration]` for a deposit quote. The quote multiplies your unit price by the selected count or the requested stack size and stack count. A missing quote returns zero. This fixture does not calculate native prices.

To check an Era bid or buyout, set `auctions.open=true`, query the item and call `ctx.advance(0)`. After the addon calls `PlaceAuctionBid`, inspect `ctx.state().auctions.bidRequest`. The latest valid request records `kind` (list or bidder), visible `index`, `amount` in copper and `itemID` when supplied. Closing the auction house clears it. No money, bids or items change. This check cannot prove hardware authorization or server acceptance.

To post on Era, give the character enough money and an eligible bag stack.
With pinned UI sources, supply the stack's vendor `price` and `pricePerUnit`
in copper. The Blizzard sell panel uses them to propose a starting bid.
Set `auctions.open = true` and supply a deposit quote. Pick up the stack
with `C_Container.PickupContainerItem` and call `ClickAuctionSellItemButton`.
`PostAuction(bid, buyout, duration, size, stacks)` queues one stack per
`ctx.advance(0)`. `CancelSell()` preserves completed listings. With
`auctions.confirmPost = true`, retry the same request with a sixth argument
of `true` after the warning. `auctions.depositRate` is a percentage and
defaults to 5. The quote still comes from `deposits`.
New listings have no bids. Their `timeLeft` describes the initial time band
only. For an owner list snapshot, supply `bidAmount`, `minBid`, `buyoutPrice`
and `timeLeft` on each active row.

With local UI source, level 9 runs the store inbound wrappers for visibility,
escape and attribute requests. Product selection stops at the request.
No checkout or external service runs.

### Request traces and client services

On both clients at level 9, assign a font before writing nonempty text to a Lua font string. For example, use `local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")`. You can also call `SetFont` or `SetFontObject` before `SetText`. A bare font string raises `Font not set` and keeps its initial nil text.

On either client at level 9, use `ctx.namedTextColors(fontString)` to inspect a copy of the RGB triples for named color tags. After `fontString:SetText("|cnNORMAL_FONT_COLOR:Title|r")`, read `ctx.namedTextColors(fontString).NORMAL_FONT_COLOR`. The snapshot uses the current build's captured palette when text changes or the font string receives `OnColorsUpdated()`. Escaped tags, unknown names and item quality tags have no entry.

On Forever at level 9, `ctx.itemTextColors(fontString)` returns a copy of the RGB triples for recognized item quality tags in the current text. For example, after `fontString:SetText("|cnIQ3:Rare|r")`, inspect `ctx.itemTextColors(fontString)[3]`. Set an override, then exercise the addon's refresh path. The snapshot changes when the font string receives `OnColorsUpdated()` or new text. The stock scrolling message frame refreshes lines with visible history entries. The source markup and base text color stay unchanged. This check covers item quality tags only. Confirm final appearance in game.

On either client, use `ctx.state({ colorOverrides = { [Enum.ColorOverride.ItemQualityPoor] = { 0, 1, 0 } } })` to supply a complete map of RGB triples. Each channel ranges from 0 to 1. Added, changed and removed keys send `COLOR_OVERRIDE_UPDATED` in numeric order. An empty map removes each key. Use `ctx.state({ colorOverrides = false })` to send one `COLOR_OVERRIDES_RESET` when overrides exist. Only Forever exposes the override APIs. The Era fixture tests listeners without changing rendered colors.

On Era, set `ctx.character({ player = { eclipseDirection = "sun" } })` and change the direction to `"moon"` or `"none"`. Only changes between these three values fire `ECLIPSE_DIRECTION_CHANGE`. The listener can read the new direction with `GetEclipseDirection()`. Forever lacks this getter. Use `ctx.character({ eclipseDirectionNotice = "moon" })` there to check a listener with a supplied direction string. The notice fires once. Passing false clears it silently. This tests delivery only.

On both clients, type into the visible
`LFGListingFrame.ActivityView.Comment.EditBox` with `ctx.type`.
Posting or updating a premade listing carries the user edit into
`C_LFGList.GetActiveEntryInfo().comment`. Clearing creation fields clears
the box. Copying the active entry restores its comment. A script-only
text change does not supply a user edit.

After `SetMouselookOverrideBinding(key, command)`, read the last request
in `ctx.character().bindings.mouselookOverrideRequest`. It contains the
normalized key and optional command. The request leaves normal bindings
and mouse state unchanged. No input runs.

With pinned Era source, call `SlashCmdList.TRANSMOG_OUTFIT("!2")` directly to select a fixture outfit with `playerFacingOutfitIndex=2`. A second call with `"2"` toggles back to the equipped outfit. Era supplies no `/outfit` alias. This fixture cannot establish live feature availability.

Both pinned clients use the stock `SlashCmdList.DUMP` handler with the
offline data formatter. The warning preference still applies. A function
call in the input produces an unsupported-expression message. Plans
continue to reject `/dump`.

With pinned UI source, both clients run the stock permission checks for
`SlashCmdList.SCRIPT` and `SlashCmdList.TABLEINSPECT`. After the checks
pass, read `ctx.character().scriptRequest` for the original text or
`ctx.character().tableInspectRequest` for a dotted path to an accessible
table. For example, inspecting `MyAddon.settings` records that path
when both keys exist and the result is a table. The lookup uses raw keys.
Calls, missing paths and automatic frame selection stay unresolved.
No command text runs and no inspector window opens. Reload clears both
requests. These handlers do not extend the plan command allow list.

On Forever, inspect these local requests after an addon calls the API.
They do not establish server acceptance or change the player's account.

- Set `account.subscriptionInterstitial` in `ctx.state`. After a response,
  `ctx.state().subscriptionResponse` holds the prompt type and response enum.
- Select a quest with visible rewards. After `ProcessQuestLogRewardFactions()`,
  `ctx.character().quests.rewardFactionRequest` holds its ID.
- Set `itemInteraction.info`, open an ItemInteraction NPC fixture and select
  an item with `C_ItemInteraction.SetPendingItem`. After
  `PerformItemInteraction()`, `ctx.state().itemInteractionRequest` holds
  the item GUID and optional spell ID. Replacing the selected item
  invalidates the request target. The harness spends no currency or items.

On both clients, change a unit's numeric mana between snapshots to receive
`UNIT_MANA(unit)`. Keep the same target or party member GUID. For a unit
with another primary resource, set `powerByType[0]={power=50,maxPower=80}`
and change its `power`. A capacity change alone sends no mana callback.

For the idle readings of `GetRaisedFrameLevel` and `IsPreventingSecretValues`,
use a fresh anonymous frame. A raised or restricted frame still reports a
default. Do not infer stack order or secret handling from the idle result.

With the pinned Forever UI source at level 9, call `ShowMacroFrame()` to
open the stock editor. Its first load fires `ADDON_LOADED` for
`Blizzard_MacroUI`. Check `MacroFrame:IsShown()` and
`MacroFrame:GetParent() == UIParent`. Reopening keeps the same startup
function and does not fire another load event.

With pinned Era UI source, call `MacroFrame_LoadUI()` to load the stock
macro editor. The editor replaces the empty save function before
`ADDON_LOADED`. Without the stock TOC, the runner reports the addon load
without creating editor frames. `EditMacro` updates the stored macro body
(check it with `GetMacroBody`).

Both clients start with the simulated housing service off. To test an incoming
item notification, use `ctx.state({housing={enabled=true, acquiredItem={itemType=Enum.HousingItemToastType.Decor, itemName="Chair", icon=42}}})`.
The icon is optional. The notification is consumed once per supplied snapshot
and grants no item. Use `ctx.state({housing=false})` to reset the fixture.

The level 9 housing service is an offline fixture. The client snapshots do not confirm live access. Check the service query again when `HOUSING_SERVICES_AVAILABILITY_UPDATED` fires. To test updates while it stays enabled, keep the fields you need in each snapshot.

```lua
local house = { enabled = true, inside = true, editorReady = false,
    catalog = { categories = {}, subcategories = {} } }
ctx.state({ housing = house })
house.market, house.editorReady = true, true
house.catalog.categories[4] = { name = "Lighting" }
house.catalog.subcategories[6] = { name = "Lamps", parentCategoryID = 4 }
ctx.state({ housing = house })
```

The second snapshot changes market and editor availability and reports category 4 and subcategory 6. Unchanged rows produce no further notifications. Forever also reports changes to `blueprints.availability` through `HOUSING_BLUEPRINTS_AVAILABILITY_CHANGED`.

Place a stored decoration, return it to storage or destroy a stored entry in the fixture to test `HOUSING_STORAGE_ENTRY_UPDATED`. The callback carries `entryType`, `recordID` and `variantIdentifier`. Use that key with `C_HousingCatalog.GetCatalogEntryInfo` to read the updated total. Preview placement does not consume stored items.

On both pinned clients, create `ModelSceneControlFrameTemplate` and let the parent initialize its buttons. Calling `OnLoad` directly on the rotate or reset button raises an error because the base mixin has no such method. The template does not register these child methods as load scripts.

At level 9, `hooksecurefunc` raises an error before it replaces a client function marked `SecureHooksAllowed=false` on the matching build. For example, both clients forbid hooks on `Mixin`. An addon's own table can still define and hook a method with that name. A successful offline hook does not establish live permission.

For paged aura tests, put more matching entries in `ctx.character({auras={player=...}})` than the batch size. Pass the first result from `C_UnitAuras.GetAuraSlots` back as the fourth argument until it returns nil. Process the slots on that last page too. Treat tokens as opaque and keep the fixture stable between pages. Changing a returned aura's `points` list leaves the fixture intact.

With Forever UI source, `CustomAuraContainerTemplate` runs Blizzard's aura group priority and frame assignment code. Supply distinct numeric `instanceID` values in `ctx.character({auras={player=...}})`. After a change, fire `UNIT_AURA` and advance a frame. A retained aura keeps its button when its priority changes. Without local UI source, the simulator assigns frames. Use a live check for placement or secret aura data.

From level 10, Blizzard's own code may change a protected frame in combat, as in the game. A call is refused and reported as a blocked combat action in these cases:

- The addon or the test is on the path of the call. This includes a call to Blizzard's function, a hook, a callback, and a timer or script that the addon sets, also with Blizzard's function. A `ctx` action, such as `ctx.fire`, `ctx.advance` or `ctx.click`, starts a new path.
- A Blizzard function on that path names a game global that the addon or the test replaced, for example with `ctx.mock`.
- The path is not clear.

The fake client does not see a value that an addon wrote into Blizzard's frame or table. It does not see a replaced global that only a finished helper function read. It does not see a callback in a table that ends with `return other()`. In the game these can also block the call.

At level 9, `ct verify-addon` fails on blocked combat or protected actions, retained frozen table changes and disallowed secret keys. It checks before each reload and at test completion, even with `failOnError=false`. Ordinary `ct test` keeps the assertion result, names the test in a warning and reports LOW confidence for that client. Call `ctx.assertClean()` to fail at the point of detection.

When an addon uses these table restrictions, `ct test` and `ct verify-addon` warn about the limits. These calls prevent HIGH confidence. On Forever this includes a custom aura group created by addon code when the pinned UI sets the security option on its frame map. Both clients enforce the documented static hook bans offline. Dynamic calls to `setsecurehookforbidden` remain unsupported and fail `ct test --strict`.

At level 9, call `ctx.assertClean()` after using `SetTableSecurityOption(t, Enum.TableSecurityOption.DisallowSecretKeys)` on Era or `settablesecurity(t, Enum.TableSecurityOption.DisallowSecretKeys)` on Forever. The client wrapper rejects `rawset` with a secret key immediately. A retained secret key from a direct assignment fails the clean check. A secret value under an ordinary key is allowed. The check cannot see reads, removed keys or writes to tables that have already been collected. With Forever UI source loaded, the stock aura group's frame map also raises an immediate error on a normal read or write with an absent secret key. Raw reads and ordinary access to existing keys bypass the aura map's metatable.

At level 9, `table.freeze(t)` marks the original table for `table.isfrozen(t)`. Call `ctx.assertClean()` to detect changed keys, values or metatable identity. Checks are shallow and keep the first snapshot. Nested tables and writes delegated to another table through `__newindex` stay independent. The snapshot preserves weak keys and values. Keep a reference to entries you want to check. Garbage collection can remove them before the check. The harness rejects `rawset`, `setmetatable`, `table.insert`, `table.remove` and `table.sort` on frozen tables immediately. This includes `tinsert`, `tremove`, `sort`, `wipe`, `table.wipe`, `table.removemulti`, `tUnorderedRemove` and Forever’s `table.removeunordered`. Unordered removal checks the table before it moves the last element. Hook a mutable frame after copying a frozen mixin onto it. A direct hook cannot replace a frozen field. The harness immediately rejects a new key on a frozen table that originally had no metatable. The addon still sees nil from `getmetatable`. For a level 9 TOC whose Lua files mention `freeze`, the runner also guards field and index assignments in those files in memory. This catches replacement and deletion of existing keys at the write, even through a local alias. An existing `__newindex` handler can still delegate missing keys. The guard leaves the original table intact for reads, iteration and length checks. Level 9 rejects freezing `_G`, the standard libraries, client API namespaces, `Enum`, `Constants` and their immediate groups. The same rule covers frames already present at setup and shared widget metatables and method tables, even for widget types initialized later. An alias still refers to the same protected table. The harness cannot generally identify who created a table passed between addons.

Keep `ctx.assertClean()` after the action. Test hooks, XML scripts, dynamically loaded text and other TOCs can bypass the write guard. Function declarations and writes that freeze the target during evaluation can also escape it. The runner uses the original chunk if the extra guard cannot compile. An audit can miss a write undone before the check. Calls to `table.freeze` still limit confidence.

At level 9, call `ctx.assertClean()` to catch addon attempts to use `SetMoveEnabled`, `SetTurnEnabled`, `Stuck` or `PortGraveyard`. The check includes attempts during addon loading and outside combat. It reports the count and first blocked action even with `allowTaint=true`. The harness performs no movement, death or transport. Calls from simulated secure stock code remain unresolved.

Supply one gamepad event’s allowances with `ctx.state({limitedInput={[Enum.LimitedInputType.MouseWheel]=true}})`. After `SimulateMouseWheel(1)`, `C_LimitedInput.LimitedInputAllowed(Enum.LimitedInputType.MouseWheel)` returns false. A second attempt fails `ctx.assertClean()`. Supply a new map to reset allowances or `limitedInput=false` to clear them. `SetCursorPosition`, `SimulateMouseDown` and `SimulateMouseUp` consume MouseMove, MouseDown and MouseUp respectively. `SimulateMouseClick` requires both down and up. The harness sends no input and leaves the cursor in place.

On both clients, `forceinsecure()` makes the current execution path
insecure, including nested calls. Secure calls, event handlers, timers and
runner steps restore the previous status on return. This models explicit
taint only. The simulator cannot track every transfer through Lua values.

An ordinary addon call to `issecurevalue` returns false. The simulator has
no taint owner to report. For simulated stock callers the value check stays
unresolved. `dropsecretaccess()` disables the immediate function's
`canaccesssecrets()` result while leaving sibling functions unchanged.

On Era, start with `ctx.character({traits={glyphSlots={}}})`. Set `glyphSlots={[2]=101}`, change spell 101 to 102, then supply an empty map. Listeners receive `GLYPH_ADDED`, `GLYPH_UPDATED` and `GLYPH_REMOVED` for slot 2. Both snapshots must include a map. A new `traits.glyphUseSpellID` sends `USE_GLYPH` independently. These fixtures leave the glyph UI and spellbook unchanged.

On either build, change `player.runes[2].type` between numeric values to send `RUNE_TYPE_UPDATE` for slot 2. A change between boolean `ready` values sends `RUNE_POWER_UPDATE` with the slot and readiness. Forever has no `GetRuneType`. With `secrets.all=true`, Forever hides both callbacks’ arguments.

On Era, change `talents.selectedSpec` between distinct unlocked tabs in the
same active group. Both specialization callbacks see the new selection.
To exercise generic configuration changes, start with `traits.configs={}`.
Add a row keyed by its `ID` with `type=Enum.TraitConfigType.Generic`,
`name`, `treeIDs` and `usesSharedActionBars`. Remove it in a later snapshot.
Each changed set sends one list update after the creation or deletion callbacks.
For trait changes, supply consecutive `traits.trees` or `traits.entries` maps
keyed by ID. An empty map removes the previous records. Changed IDs arrive
in ascending order within each map. See the [draft and commit examples](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_era_trait_signals.lua)
for failed and successful commits.

On either client, use `ctx.state({scenario={scenarioID=12, tieredEntrance=true, tieredEntranceSpells={41}}})`. Change the same scenario’s icons, active spells, criteria, step or completion to exercise callbacks. Set `scenario=false` to clear it. This fixture does not enable a finder or load a tracker.

Set `pvp.battlegrounds[index].warGameEligibility={canInitiate=true,minPlayers=2,maxPlayers=5}` for either client. The query takes the list index. Both size limits are optional. Without eligibility data the query returns no values.

Both clients record `GMReportLag(1)` through `GMReportLag(6)` in `supportRequests`. Era also records bug and suggestion requests when the matching `player.gmEuropaBugsEnabled` or `player.gmEuropaSuggestionsEnabled` flag is true and `gmQuickTicketThrottled` is false or absent. The trace stores only API names.

Both clients support `pcallwithenv(fn, scope, ...)` for addon Lua functions loaded by the runner. Inside that function, `GetCurrentEnvironment()` reads the supplied scope.
`IsInGlobalEnvironment()` compares it with the addon globals.
`SwapToGlobalEnvironment()` switches the running function to those globals.
Nested calls restore the previous scope on success or failure. Save local
references to these APIs before entering a scope that lacks them. The runner
uses the direct caller, so a tail call that removes the caller can lose the
scope. Native taint propagation is outside this model.

`C_Debug.FrameXMLDebug(1)` enables a local flag and `0` disables it. Read it with no argument. No files are written.

Forever supports [virtual conduit cursors](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_virtual_cursor.lua) for a unique configured item and virtual ID. Inspect the selection through `C_Soulbinds.GetConduitCollectionDataAtCursor()`. No bag item moves. Other virtual item kinds and the native `GetCursorInfo` tuple remain unverified.

On Forever, enable `ctx.state({artifactSolveRequests={}})` to record branch and spell IDs for affordable selected archaeology projects. Set the field to false to disable it. With an enabled kiosk and `kioskSession.isHousingResetPending=false`, the reset call sets `housingResetRequested` only. Neither call supplies a server reply.

On both clients, inspect `ctx.character().cinematic.mouseOverride` after a cancel dialog changes the cinematic mouse override. This records the switch without changing playback or controlling the mouse.

For local diagnostic tests, enable `ctx.state({frameText={capacity=256}})`. Calls to `addframetext` append to `ctx.state().frameText.text` across frames. Choose 1–65536 bytes. Overflow clears the old text, and an entry larger than the buffer is discarded. Use synthetic text only. Set `frameText=false` to clear and disable capture.

Forever reads `player.insane` and `splashScreen.canShow` independently of power and menu access. With `pvp.ratedAllowed=true` and the corresponding `pvp.options.ratedSoloShuffle` or `ratedBattlegrounds` flag enabled, the rated join calls set `pvp.ratedQueueRequest` to `soloShuffle` or `battleground`. With the same permission and `pvp.options.ratedArenas=true`, `JoinArena()` records `arena`. Queue state still comes from snapshots. Reload clears the request.

On either client, supply `player.expansion` in two consecutive player snapshots. A change to that level or to `player.accountExpansion` sends `UPDATE_EXPANSION_LEVEL` with the current pair followed by the previous pair. The account level defaults to the player level. Raising the account level while switching `expansionTrial` from true to false adds a fifth argument of true.

Set `raidProfiles.loaded=false`, then provide `raidProfiles={loaded=true,{name="Group"}}` to test profile loading. A setting change alone leaves the load callback quiet.

Era inspection reads `target.specializations[i].talents[j]` or the corresponding pet data after `INSPECT_READY`. A mismatched inspection target yields no row. For arena team seasons, selecting a configured team name for reporting sets `pvp.pendingReportArenaTeamName` locally. No report is sent.

On both clients, `player.canResetTutorials` supplies the legacy reset query. With a player target and selected War Game map, inspect `ctx.character().pvp.warGameRequest`. Forever records `skirmishRequest` for a configured arena and `battlefieldMgrQueueRequest` for a world area with a matching `bgID` and `canQueue=true`. These requests leave queues and matches unchanged.

Inspect [item requests](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_item_transaction_requests.lua) through `ctx.state()`. On Era, `reforgeRequest` records the selected item's option or a restore with ID −1. On Forever, `runeforgeRequest` records a craft or upgrade in the matching legendary crafting interaction. Inventory and currency stay unchanged.

With an enabled Forever kiosk and a configured `kioskSession.blizzCon`, `C_BlizzCon2026.SetExperience` selects Dungeon or Skyborne in the local fixture. It does not start a session.

At level 9, Forever Lua files can call `import(".Local")` during TOC loading to read the first value returned by an earlier `Local.lua` in the same directory. Use `import(".Nested.Local")` for a child directory. Each TOC load has its own exports. Missing modules, cross-addon imports, traversal and calls outside loading return no value. Import never reads a file from disk.

Both clients read `talents.primarySpecID` as a specialization ID. Era reads `talents.pointBudget` separately from unspent points. Omitted values stay unknown.

Supply `arenaRatings[bracket]` under `pvp.inspect` on Era or on the inspected unit on Forever. Each row has `rating`, `seasonPlayed`, `seasonWon`, `weeklyPlayed` and `weeklyWon`. Call `NotifyInspect`, then `RequestInspectHonorData` on Era only. Advance the clock by zero before reading `GetInspectArenaData`.

To exercise social queue listeners, set both `social.quickJoinSupported` and `social.quickJoinEnabled` to true. Change rows in the `social.groups` list identified by `groupGUID` with `queues` rows containing `clientID`. Era delivers the group event without adding Quick Join methods.

On Era, set `guild.bank.bonusDepositMoney` for a bank fixture. A selected item's `reforge` table accepts [stats, sources and options](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_reforge_reads.lua). Destination choices match the source stat and its reduction. Replacing the item clears the selection.

On Forever, supply [credits display rows](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_legacy_character_forms.lua) in `player.creditsDisplayInfo`. Set `quests.treasurePickerCacheFlush=true` in a quest snapshot to send one notification without reward data.

To catch restricted calls during combat, set `ctx.state({restrictedRequests={}})`. On both clients, each zero-argument call to `TargetToggle()`, `OutageDetected()` or `ClearOutage()` appends an `{api, combat}` record to `ctx.state().restrictedRequests`. For example, after `ctx.combat(true)`, a target toggle records `{api="TargetToggle", combat=true}`. On Forever it also records `C_Debug.ToggleWindDebugMenu()` without opening a menu or granting access. Era has no verified binding for this call. The trace ignores calls with arguments. Supply an empty table to start over or `false` to clear and disable it. No target or connection changes. No permission decision is simulated. An addon call limits confidence to PARTIAL.

Enable the exception trace with `ctx.state({exceptionRequests={}})`. On both clients, `ProcessExceptionClient` records only `framesToSkip` for up to 50 reports. It does not call the error handler again. Pass `exceptionRequests=false` to clear the trace. Legacy ticket and feedback attempts appear as API names in `ctx.character().supportRequests` until reset or reload. The harness sends nothing and keeps no report text.

With `player.gmClient=true`, [debug map fixtures](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_map_debug_queries.lua) supply independent copies of `mapDebug[mapID].objects` and `portLocations`. Positions become vectors. The fixture grants no privileges.

On Forever, supply `ctx.state({account={kioskEnabled=true,kioskSession={}}})`. After `Kiosk.EnableGodMode()`, check `ctx.state().account.kioskSession.godModeRequested`. Replacing the account clears this flag even when reusing a session snapshot. This request does not change player abilities.

Check `ctx.state().mapDebugRequest` for the last valid debug location or unique object request. The player stays in place. For an enabled kiosk session fixture, `Kiosk.StartSession()` on Era and `Kiosk.StartSession(seconds)` on Forever record `account.kioskSession.startRequest` without starting a session.

On Forever, set `lfg.bestRaidChoice` to a dungeon ID in the supplied catalog. The query requires raid finder availability. A `wowLabsParty` snapshot also records ready, playlist and logout preference attempts in `wowLabsPartyRequest`. The snapshot remains unchanged.

With pinned UI source, addon classes and tutorials share Blizzard's `Object` root. The packaged class library remains available when the client source is absent.

On either client, a filled guild petition owned by an unguilded player at a valid registrar can record `ctx.state().petition.turnInRequest.title`. This does not create a guild. Kiosk fixtures accept `templateSetIndex` on Era. Forever accepts `templateSetIDs` by kiosk experience, `isInLobby` and `isHousingResetPending`. These reads require `account.kioskEnabled=true`.

Forever reads `talents.unspentPvp` and copies `talents.failedPvpTalentIDs` independently of normal talent failures. For a local Anima Diversion selection trace, set `traits.covenantSanctum.animaDiversion.traceSelection=true` and supply a node with a talent ID and normalized position. Inspect `ctx.state().animaSelectionRequest` for `talentID` and `temporary`. No currency or node changes follow.

Both clients refresh the multicast bar once when `player.multiCastTotemSpells` changes. Use `{[2]={40,41}}` for an ordered list in slot 2 and `{}` to clear it. Level-up toast queries on either client copy the configured rows without consuming queued notifications.

Pass an empty table to `GetQuestPOIs` after selecting the quest map. The simulator writes non-task quest IDs in fixture order. Era also resolves a visible POI index to its quest ID and log row. Era's `GetSuggestedGroupNum()` reads `questgiver.current.suggestedGroup`. Forever's reward cap bar reads the dungeon's `rewardCap`.

On Forever, give `pvp.battlegrounds` rows a finite numeric `sortRank` to test `SortBGList()`. Lower ranks come first. Ties keep their order, followed by unranked rows. The selected battlemaster follows its row. Without ranks the call stays unresolved. Supply the expected order from your scenario.

Use `pvp.ratedBattleground={name="Basin",teamSize=10}` for the rated queue label. The `pvp` fields `battlegroundInstanceRequest`, `randomBattlegroundInstanceRequested` and `ratedInfoRequested` capture queries without scheduling replies.

Forever's `wowLabsParty` supports `members`, `partySize`, `playlistEntryID`, `queueStartTimeMS`, `isPlayerReady`, `autoQueue` and `autoQueuePlaylistEntryID`. A supplied roster determines the size. Each member needs `playerName` and `partyMemberGUID`. These are read-only snapshots.

On both clients, War Game selections follow visible rows as headers collapse. Use `name="header"` for a section. `UpdateWarGamesList()` sets `pvp.warGameListRequested`. Era reads `pvp.arenaSeasonActive` separately from the season number. With survey questions supplied, inspect `ctx.character().gmSurveyRequests` for answers, comments and submit attempts. Use fictional comments. Reload clears this local trace.

To exercise both branches of a kiosk availability check, use `ctx.state({account={kioskEnabled=true,kioskSession={loginAvailable=true}}})`. On either client, `Kiosk.GetKioskLoginInfo()` then returns three fixed dummy strings. Set `loginAvailable=false` for no values. Omit the flag to keep the call unsupported. The flag accepts only a boolean. Never supply real login details. This fixture cannot authenticate or establish that an addon can access login data in game.

Use `ctx.state({account={kioskEnabled=true,kioskSession={isExpired=false,isCompetitive=true}}})` for kiosk reads. Era accepts `isInLobby`. Forever adds `isActive`, `isTimed`, `secondsRemaining`, `durations` by experience and `blizzCon={experience=Enum.Bc26Experience.Skyborne,coldSwapEnabled=true}`. Time values are snapshots.

Forever [Runeforge fixtures](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_runeforge_queries.lua) supply ordered `powerLists` per item or globally for a query without an item. Supply `journalLists` under `ctx.state().runeforge` for exact class, specialization, covenant and filter matches. An item's `runeforge.modifierInfo` matches the power, slot index and ordered modifiers. Building a craft description leaves the item unchanged.

For active Forever item interactions, inspect `ctx.state().itemInteractionInitializeRequested` or `scrappingMachineRequest` (`"scrap"` or `"removeCurrent"`). A scrapping request requires a pending item. No items are consumed.

On both clients, `ctx.state({userFeedback={bugSuccess=true,suggestionSuccess=false}})` supplies the two feedback results. Read `ctx.state().userFeedback.suppressNotification` after a bug report and `suggestionRequested` after a suggestion. No report text is kept or sent. Pass `userFeedback=false` to clear. On Forever, closing the fullscreen browser sets `fullscreenBrowserCloseRequested` without changing the survey.

The opt-in `telemetryRequests` list records receipt times without notification IDs. Forever also records tutorial choices and expansion trial dialog calls. On Forever, inspect `ctx.state().lobbyQueueRequest` for entry, abandon or response attempts and `wowLabsPartyRequest` for invite, accept, decline, remove or leave attempts. Entry requires an idle lobby fixture with `queueFromMainlineEnabled=true` and a valid playlist. These calls leave the supplied snapshots unchanged.

Use `ctx.character({pet={name="Fox",traceSpellbookActions=true}})` to check calls to `SetSpellbookPetAction` on either client. Inspect `ctx.character().petSpellbookRequests` for ordered `{slot=1,target=2}` records. Slots are positive integers. Targets can be positive integers or nonempty strings. The trace leaves the pet bar and cursor alone.

On Forever, `ctx.character({trade={traceCurrency=true}})` opens a trade fixture. `SetTradeCurrency(3,4)` appends `{type=3,amount=4}` to `ctx.character().tradeCurrencyRequests`. Use a positive integer type and a nonnegative integer amount. A pending invitation cannot record a request. Acceptance, money and trade notifications stay separate. Both traces report chosen behavior and clear on reset or reload.

For a common survey scale on either client, use `ctx.character({player={gmSurveyQuestions={{text="Clear?"},{text="Helpful?"}},gmSurveyAnswers={"No","Partly","Yes"}}})`. The shared list must contain one or more nonempty labels without gaps. Omit individual `answers` lists. Here `GMSurveyNumAnswers()` returns 3 as a chosen value, `GMSurveyAnswer(2,3)` returns "Yes" and `GMSurveyAnswerSubmit(2,2,"")` records that choice. Without the shared list, the count stays unknown.

Both clients read `player.gmSurveyQuestions={{text="Helpful?",answers={"Yes","No"}}}` and the optional `gmEuropaBugsEnabled`, `gmEuropaComplaintsEnabled`, `gmEuropaSuggestionsEnabled` and `gmEuropaTicketsEnabled` player flags. For War Game menus supply `pvp.warGameTypes` and `pvp.selectedWarGameType`. The [menu fixture](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_war_game_reads.lua) shows a header and a selectable map. Missing lists stay unknown.

Enable local call recording with `ctx.state({telemetryRequests={}})`. Inspect `ctx.state().telemetryRequests` for achievement calls on both clients and splash calls on Forever. Rows contain `api` and, when applicable, a nonsecret `achievementID`. Pass `false` to disable recording. Nothing leaves the harness.

On either client, set `ctx.state({arrowCallouts={[42]=true}})` to allow `C_ArrowCalloutManager.AcknowledgeCallout(42)`. Inspect `ctx.state().arrowCallouts.requests` for the ordered IDs, including repeated calls. Setting a new ID set clears the trace. Set `arrowCallouts=false` to disable it. The trace neither displays nor dismisses a callout.

On Forever, set `ctx.state({prototypeDialog={options={[31]={[2]=true},[8]={}}}})`. This permits choice 2 on instance 31 and removal requests for either instance. Inspect `ctx.state().prototypeDialog.requests` for ordered entries such as `{"SelectOption",31,2}` and `{"EnsureRemoved",8}`. Specify exact nonnegative integer IDs and indices. Missing options and unknown instances remain unresolved. Replace the fixture to change the available dialogs and reset the trace. Use `prototypeDialog=false` to disable it. Requests do not open or dismiss UI.

With `ctx.character({discord={enabled=true,authorized=true}})` on Forever, `C_Discord.RefreshAuth()` sets `discord.authRefreshRequested` until reload or fixture replacement. This models an attempt only. It preserves the supplied account state.

On either client, enable `ctx.character({quests={tracePOIOverlap=true}})` before testing quest map setup. Calls to `SetPOIIconOverlapDistance(0)` and `SetPOIIconOverlapPushDistance(2)` append ordered records to `ctx.character().poiOverlapRequests`, each with the API name in `api` and the requested `index`. Only single nonnegative integer arguments qualify. Reset and reload clear the records. Check pin placement in game.

In `ctx.character()`, Era records the specialization index in `unlearnSpecializationRequest`. On Forever, `UnlearnSpecialization(2,false)` records `{specIndex=2,isPet=false}` when `talents.tabs[2]` exists. Use `true` for an index in `pet.specializations`. Missing targets stay unresolved. Neither client changes the specialization. Both `ctx.character({reset=true})` and `ctx.reload()` clear specialization, channel silence, atlas and table inspection requests.

Forever records `discord.authorizationRequested` and `discord.guildLobbyUpdateRequested`. These requests do not remove talents, authorize accounts or contact a service.

Forever supports these optional inputs.

- Set `ctx.state({progression={showIslandsWeeklyPOI=true}})` independently of the weekly quest ID.
- Supply `ctx.state({wowLabsParty={isFastLogin=true,isFindingMatch=false,isInPrematch=false}})` for independent lobby flags. `C_WoWLabsMatchmaking.ClearFastLogin()` clears only an explicit fast login flag. Omitted flags remain unresolved. No match or game mode starts.
- Use `ctx.state({wowLabsParty={invites={{playerName="Scout",inviterGUID="Player-1-101"}},playerGUID="Player-1-100",isPartyFull=false,isPartyLeader=true,isAlone=false}})` to test party reads. Invite indices start at zero. Clear with `wowLabsParty=false`. Login and queue access stay unchanged.
- Set `pvp.rewardPacks[id].artifactPower` in a character fixture for an explicit amount.
- Supply `player.scriptBucketThrottleLimits` in a character fixture with all four nonnegative millisecond values. Prefix `PerSecondNormal`, `PerSecondRestricted`, `BurstNormal` and `BurstRestricted` with `luaScriptBucketThrottleMaxMs`. The query returns a copy. Without data it reports a default and returns no values. The harness does not enforce client execution limits.

After creating an active premade listing, replace it with `ctx.character({lfg={entryExpiration="timeout"}})` or use `"tooManyPlayers"`. Only an existing listing can expire. Removing it without a reason skips the expiry notice.

Both clients accept `exclusiveSpecialization` and `exclusiveClass` on spellbook spells and pet actions for `IsSpellClassOrSpec`. Quest map rows accept `poiChildDepth`, `poiIsQuestStart`, `poiInProgress`, `isCombatAllyQuest` and `isMeta`.

Use `ctx.character({lootNotifications={itemAvailable={itemTooltip="Cloth",lootHandle=33},rollWon={itemLink="item:2589",rollQuantity=2,rollType=1,roll=84,upgraded=false}}})` for explicit loot notices on either client. They do not change the inventory.
Era also accepts `lootNotifications.historyAutoShow={rollID=61,isMasterLoot=true}` to display an existing loot history entry.

At level 9, `C_CVar.GetCVarInfo(name)` reads storage, lock, security and read-only flags from the recorded command list. Some listed names have no results. A test can check this with `select("#", C_CVar.GetCVarInfo(name))`. Current values come from the simulated client. A successful offline write cannot prove that the game accepts the same write.

On either client, `ctx.state({testCVars={"Example"}})` marks registered settings for `C_CVar.ResetTestCVars()`. Only changed settings with known defaults reset. Use `testCVars=false` to clear the list.

On Era, `ctx.state({lobbyQueue={isQueueActive=true}})` supplies only the membership query. On Forever, supply `ctx.state({lobbyQueue={isQueueActive=true, playlistEntryID=Enum.PartyPlaylistEntry.DuoGameMode, queueState=Enum.PlunderstormQueueState.Proposed, queueStartTime=12.5}})` to test queue status displays. Set `lobbyQueue.queueFromMainlineEnabled` and `wowLabsParty.canEnterMatchmaking` independently to exercise eligibility checks. Clear the snapshot with `lobbyQueue=false`. No mode or queue service starts.

On either client, set `ctx.state({account={kioskEnabled=true}})` to test
menu and chat restrictions without opening a kiosk session. In
`ctx.character`, supply `macros.runningIndex` and `macros.runningButton`
to test queries from inside a macro. Each field is optional. The harness
does not execute a macro or derive this context from a request.

On Forever, use `ctx.character({macros={itemIconProfile="71427-25039"}})` to select the recorded 25,039-item picker or `"71346-25026"` for the shorter list. Set this before opening a picker. Release existing icon providers first because they cache the list. Omitting the field keeps the 25,038-item default. Selecting a list does not change the client build or grant calibration credit.

Supply `ctx.character({macros={{name="Save",body="/say original"}}})` to test edits. On both clients, `EditMacro(1,nil,nil,"/say updated")` changes the supplied body. Check it with `GetMacroBody("Save")`. Omitted fields stay unchanged. Character slots start at 121. Name lookup checks account slots first. An edit in combat leaves the fixture unchanged and fails `ctx.assertClean()`. Macro text never runs.

For guild news, place a `GUILD_EVENT` or `GUILD_ANNOUNCEMENT` in an event
row under `ctx.state` → `calendar.days["2027-01-02"]`. Changing a guild
event or its position refreshes listeners. Editing an unrelated personal
event leaves them quiet. This works independently of the calendar button.

On Era, set `barber.open` and `barber.confirmPending` in `ctx.state` to
confirm a pending customization once. On Forever, set an item's
`followerAbilityCastResults[followerGUID][abilityID]` to a value from
`Enum.FollowerAbilityCastResult`. The query reads the item on the cursor.
Supply `lootNotifications.questLoot={questID=34,itemLink="item:2589",quantity=2}`
or `lootNotifications.questCurrencyLoot={questID=57,currencyID=18,quantity=3}`
in `ctx.character` for incoming notices. Neither notice grants rewards.

With `player={vehicle=true,controllingVehicle=true}`, the vehicle aim start
and stop calls record `ctx.character().vehicleAimRequest` with a direction
and phase. Supply a finite `player.vehicleAimNormPower` for the controlling
seat to read with `VehicleAimGetNormPower()`. Increment, decrement, angle
and power requests record `{kind="increment"|"decrement"|"angle"|"power", value=n}`.
They leave the supplied power unchanged. On Forever, the stock spell display passes its attached world loot
object and button to the client. Read `worldLootRequest.unitToken` and
`worldLootRequest.isLeftClick` on the character snapshot. These traces leave
pitch, movement and ownership unchanged. Reset and reload clear them.

Both tracks support `interaction.type=Enum.PlayerInteractionType.Registrar`.
To exercise a guild charter offer, set `ctx.state` with an originator's
`petition` record and set `petition.offerTargetGUID` to the targeted player.
Check `petition.offerRequest` for the target GUID and title. The offer adds
no signature. On a quest row, a `criteriaUpdate` with `specificTreeID`,
`description`, `numFulfilled` and `numRequired` sends one progress update.

`ClearBattlemaster()` clears the selected battleground and preserves queues.
Set `pvp.spectator` to true or false for the spectating query on either
client. An absent flag returns nil on Era and false on Forever.
On either client, set `pvp.spectator=false` explicitly to record a start request. For an active spectator, supply `ctx.character({pvp={spectator=true,spectateTarget={targetName="Scout",qualityBySlot={[16]=3}}}})`. Slot zero is valid. Missing qualities remain unresolved. Read `ctx.character().pvp.spectateRequest` for the last request (`start`, `next`, `previous` or `leave`). Supply the next PvP snapshot to change the target or stop spectating. Requests do not change game mode or generate server replies. Reload clears the request. The target and request APIs use chosen conventions from Forever UI code and limit confidence to PARTIAL on both clients.

On Era, set `player.wantsAlteredForm` to true or false to test the legacy `WantsAlteredForm()` player preview fallback. It shares the player value with `C_UnitAuras.WantsAlteredForm("player")`. An omitted preference leaves the global query unanswered.

On Era, `QuestPOIGetQuestIDByIndex(1)` reads the first ID in the selected map's `GetQuestPOIs` list, including quests under collapsed headers. Use `QuestPOIGetQuestIDByVisibleIndex` for visible rows. On Forever, `ClearAutoAcceptQuestSound()` removes the configured sound kit for future requests. It leaves active sound handles alone. Set `sounds.autoAcceptQuestSoundKitID` again to restore playback. Both operations use chosen behavior and limit confidence to PARTIAL.

On Forever, changes to
`pvp.battlegrounds`, `pvp.brawl` and `pvp.specialBrawl` notify the PvP lists.
Supply `sounds.autoAcceptQuestSoundKitID` to observe the sound request from
`PlayAutoAcceptQuestSound()`.

Both clients read `input.wowMouseDetected` independently of the current input
device. For a connected Battle.net friend with an online game account, supply
`social.joinConfirmations[gameAccountID]={questSessionActive=true,tank=false,healer=true,dps=false}`.
Requesting an invite now prompts for confirmation. The harness records the
selected roles locally. Forever can also use `social.friendInviteNames[guid]`
to display a name for friend verification. Changing location visibility with
`SetAllowRecentAlliesSeeLocation` on Forever notifies listeners after the write.

On Forever, supply `player.specialSplashScreen`, `stats.corruption`,
`stats.corruptionResistance` and `stats.corruptionEffects` as needed. Each
effect has a name, description and minimum corruption (`minCorruption`).
On both clients, set `stats.resistancePercent[casterLevel][resistance]` for each observed pair.
Unspecified pairs return zero on Forever and no value on Era.

On either client, `C_WowSurvey.OpenSurvey()` sets `ctx.state().surveyOpenRequested`
without opening a browser. On Forever, an eligible `progression.partyPoses`
row with `hasExtraAction=true` allows `C_PartyPose.ExtraAction(id)` to record
`ctx.state().partyPoseExtraActionRequest`. These traces cannot confirm service success.

On both clients, `RunScript` leaves the supplied text in
`ctx.character().scriptRequest`. On Forever, `C_ClickBindings.ExecuteBinding`
records `targetToken`, `button` and `modifiers` in `clickBindingRequest`.
Neither request executes. Reset and reload clear the traces.

On either client, change one or more `modelInfo` tables (`scenes`, `actors`, `displays`, `cameras`) through `ctx.state` to receive one `UI_MODEL_SCENE_INFO_UPDATED()`. Repeating the snapshot or changing only `uiCameras` does nothing.

To test `CLUB_STREAMS_LOADED(7)`, apply `ctx.character({social={clubsEnabled=true,clubs={{clubId=7,streamsPending=true}}}})`. In the next snapshot replace `streamsPending=true` with `streams={}` or a populated list. The listener can read the new list with `C_Club.GetStreams(7)`. An initial list alone does not signal completion.

On Era, use `ctx.state({ incomingAccountCurrency = true })` or
`ctx.state({ incomingAuctionReplication = true })` to test a listener for
`ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED` or `REPLICATE_ITEM_LIST_UPDATE`.
Each call supplies a single notification with no arguments. Neither changes
the data or enables a service. On Forever, call
`C_CurrencyInfo.RequestCurrencyDataForAccountCharacters()` or
`C_AuctionHouse.ReplicateItems()`. Use `ctx.advance(0)` for the auction result.

To test an addon's response to a client diagnostic, use
`ctx.state({incomingWarning="Example exceeded its execution limit"})` or
`ctx.state({incomingForbidden={addon="Example",call="UseAction()"}})`.
Each delivery reaches registered listeners, including repeat warnings.
These fixtures cannot establish whether the client would issue a warning
or forbid a particular call.

On both tracks, `location.minimapPing={unitTarget="party1",x=0.2,y=-0.1}`
delivers one callback in unit, y, x order. Change `player.looking` or
`player.turning` to exercise start and stop events. Select an open trainer
service, then update its description under the same spell ID. On Era,
change `craft.recipes` while the window stays open to trigger a refresh.

On Forever, change `location.minimap.questBlobs[questID]` between true
and false to exercise boundary callbacks. Supply
`talents={failedLearn="talent",failedTalentIDs={417,304},locked=true}`
to read the failure list during the callback. Clearing it preserves the lock.

Read `ctx.character().macroRequest` after `RunMacro`, `C_Macro.RunMacroText`
or `StopMacro`. The last request has kind `run`, `text` or `stop` and retains
the supplied macro or text and button. `ctx.character().urlRequest` holds
`{url=...}` for `LaunchURL` or `{index=...,param=...}` for `LoadURLIndex`.
Reset and reload clear both traces. No macro runs and no browser opens.

Both clients accept `location.closestUnits[id]` and `location.closestObjects[id]`
with `x`, `y` and `distance`. On Era, configure `pvp.arenaSeasonUsesTeams`
and `pvp.arenaTeams`. Inspect `pvp.arenaTeamRequest` after roster open, sort
or close. Supply `pvp.arenaTeamRosterUpdate={allowQuery=false}` for the reply
or an empty record to omit the flag. Sorting leaves fixture order unchanged.

On Forever, set `traits.ardenwealdGarden={accessible=true,data={active=2,ready=1,remainingSeconds=45}}`.
For a LegendaryCrafting interaction, supply `interaction.runeforgeIsUpgrade`
as a boolean. Close with `C_LegendaryCrafting.CloseRuneforgeInteraction()`.
In `ctx.state`, set `progression.activeTimerunningSeasonID` independently of
the player's `progression.timerunningSeasonID`. Scrapping queue edits signal
`SCRAPPING_MACHINE_PENDING_ITEM_CHANGED` after the change and preserve items.

On Forever, supply a complete artifact snapshot with `ctx.state`. For example,

```lua
ctx.state({ progression = { remixArtifact = {
    slots = { [16] = true },
    appearances = { [7] = { uiCameraID = 8, altHandUICameraID = 9 } },
    current = { itemID = 12, specIndex = 2, traitTreeID = 31,
        artifactAppearanceID = 7, appearanceModID = 0, altOnTop = true,
        art = { textureKit = "bronze", titleName = "Hourglass",
            uiModelSceneID = 3, spellVisualKitID = 4 } },
} } })
```

Unlisted slots return false. Omit `current` for a closed selection. Optional fields include `specIndex`, `traitTreeID`, `art`, `altItemID`, `itemAppearanceID` and `altItemAppearanceID`. Clearing the selection keeps equipped slots and appearance cameras. This fixture does not start a season or open a panel.

### Achievement, cursor and service fixtures

On either client, give `ctx.character` an `achievements.latestUpdatedStats` list
of IDs and a separate list in `achievements.comparisons[unit].latestUpdatedStats`.
Search tab changes use that catalog. Forever also accepts a focused achievement.
`SetCursorByMode` changes the pointer without dropping the held item. On Era,
use an occupied equipment slot for its portrait or the open merchant sell cursor.

On Era, use `ctx.character({lfg={legacySearch={browse={typeID=2,dungeonID=64,traceRequests=true}}}})` to trace outbound calls. After `SearchLFGJoin(2,64)`, the first entry in `ctx.character().legacySearchRequests` is `{"SearchLFGJoin",2,64}`. The same list captures `SearchLFGSort("name")`, `RefreshLFGList()`, `SetLFGComment("Ready")` and `SearchLFGLeave()` in order. Reset or reload clears it. The supplied results and joined ID stay unchanged. Neither finder is enabled.

On Forever, set `location.drivable` for area checks. Set
`lfg.legacySearch.browse={typeID=1,dungeonID=7,sortOrders={name={2,1}}}`
with two search results to exercise join, sort, refresh and leave. Supply
`lfg.raidChoiceOrder` separately. Queue comments require a listed raid queue.

Use the matching `Enum.PlayerInteractionType` in `interaction.type` on Forever.
For AnimaDiversion supply `interaction.animaFrame={textureKit="NightFae",title="Channel",mapID=15}`.
For CovenantPreview pair `interaction.playerChoiceResponseID=7` with
`traits.covenantPreviews[7]`. For CovenantSanctum set
`traits.covenantSanctum={canDepositAnima=true,renownCatchUp=false}`.
Check `interaction.depositRequested` for a deposit request. Funds stay unchanged.
Advance one frame for the catch-up reply. Replacing the snapshot cancels it.

In Forever `ctx.state`, change `account.subscriptionInterstitial` to
`Enum.SubscriptionInterstitialType.MaxLevel` or change loaded
`account.preferredPlay={loaded=true,preferredLocaleID=2}` to exercise notifications.
For archaeology, set `archaeology.historyAvailable=true` before selecting
the artifact. Increase its `completionCount` in the same race's `artifacts`
on the next loaded snapshot. Loading history alone cannot prove completion.

### Stock entry points and offline requests

Local Forever UI source supplies bootstrap functions for Artifact, Anima
Diversion, Covenant Preview, Order Hall, Runeforge, Azerite and Essence panels.
An entry point can request a load. Supply the loaded panel to test forwarding.
Both clients use stock war game slash handlers with local source. Requests
stay in the PvP fixture. Era arena team commands require
`pvp.arenaSeasonUsesTeams=true`. Set `pvp.arenaTeamInvite={inviter="Scout",teamName="Pair"}`
to receive an invitation. Inspect `pvp.arenaTeamRequest` for the response.

Both clients accept `sortRank` on quest log headers and rows. Sort categories
and quests separately. Ties retain input order and unranked rows come last.
Set `introSlot` on a spellbook row to announce a pending action bar spell.
Completing the introduction preserves occupied slots. On Forever, set
`player.actionBar.bottomLeftRequestAccepted=true` for one accepted request.

On Forever, a current archaeology project with `fragmentsPerKeystone` and
`sockets` from 0 to 4 can reserve matching bag items. Removal releases the
highest occupied slot. Inventory stays unchanged. For an open Island Queue
interaction, set `difficulties` rows with `difficultyId` and `previewRewardQuestId`.
The request records `requestedDifficultyID` and reward preload uses the quest cache.

To test detached tool panels, use `ctx.character({screen={allowWindows=true}})`.
By default `CreateWindow` returns nil. The fixture tracks position, size limits,
focus and topmost state without opening a desktop window.

### Talent previews, requests and item services

On Era, supply `pet.talents.tabs` and `pet.talents.unspent` independently of
player talents. Preview points report talent, tab, group and points on the
player or pet event. Previewing a primary tree leaves the learned tree intact.

Both clients record war game requests in `pvp.warGameRequest`. A numeric
`pvp.season` change updates listeners. On Era, set `pvp.worldQueueNames.entry`
or `.queue` for a world PvP request.

On either client, `pvp.rewardsAvailable=true` and a complete `pvp.options` record supply next-frame replies to `RequestPVPRewards()` and `RequestPVPOptionsEnabled()`. Set all five boolean fields in `options` (`wargameBattlegrounds`, `ratedBattlegrounds`, `ratedArenas`, `ratedSoloShuffle` and `ratedBGBlitz`). Replacing the PvP snapshot cancels pending replies. With `ratedAllowed=true` and `options.ratedBattlegrounds=true`, `JoinRatedBattlefield()` records `ratedQueueRequest="battleground"`.

To check Era arena charter requests, set `ctx.character({pvp={arenaSeasonUsesTeams=true},interaction={type=Enum.PlayerInteractionType.Registrar}})`. Supply `ctx.state({petition={petitionType="arena",itemPrices={[2]=500}}})` before `BuyArenaCharter(2,"Team")`. The purchase uses a button index from 1 to 3. For submission, supply an arena petition with `filled=true`, `isOriginator=true` and `teamSize=3`. Call `TurnInArenaPetition(3,0,0,0,1,1,1,1,2,0,0,1)` with team size, background RGB, emblem ID and RGB, then border ID and RGB. Read the API name and positional arguments in each `ctx.character().arenaCharterRequests` entry. Reset and reload clear the trace.

On Era, set `pvp.arenaSeasonUsesTeams=true` and supply `arenaTeams[1]`. Then `JoinArena(1,1,1)` records `pvp.arenaJoinRequest.teamIndex=1`. With `pvp.skirmishes[2]={}`, `JoinSkirmish(2,1)` records `pvp.skirmishRequest={arenaID=2,asGroup=true}`. Omit the second argument for a solo request. Reload clears join requests. These fixtures limit confidence to PARTIAL and do not enable panels, create queues or start matches.


An eligible neutral Pandaren fixture uses `player.canSelectFaction=true`.
Set `questgiver.current.autoLaunched` separately from auto-accept.

On Forever, `traits.covenantSanctum` supplies renown levels and rewards keyed
by covenant ID, anima, currencies, features and reservoir access. Its
`animaDiversion` table holds the origin, node positions, costs and progress.
Use `ctx.state` with `scrappingMachine={name="Recycler",spellID=42}` or
`runeforge` with `craftSpellID`, `currencies` and `modifiers`. Supply
`item.runeforge` components, preview and upgrade costs keyed by candidate GUID
or item ID. No server conversion occurs. A map's `digSites[i].poiBlobID`
answers visible blob queries after `ArchaeologyMapUpdateAll`.

With local Forever UI source, the harness loads the companion configuration
and Covenant choice toast mixins. Supply the child frames they reference.
Vector graphics regions track known SVG paths and file IDs without rendering.

### Progress and movement fixtures

On both clients, equip an item and set `ctx.state({azerite={location={equipmentSlotIndex=2}, xp=30, level=9}})`
for the item in slot 2. Subsequent XP and level changes on that item report
old and new values. Supply `unlockedEmpoweredItemsInfo` as an array of
`{unlockedItem={equipmentSlotIndex=3}, tierIndex=2}` records for a level change.
Replacing the item starts a new baseline.

At level 9, set `distance` on nameplates and group members. `TargetNearest()` cycles through eligible friendly and hostile units together. `TargetNearest(true)` reverses the cycle. The harness breaks distance ties by fixture order, with nameplates first. Live targeting priority is unverified.

To simulate directional searches, supply `input.targetConeAngle` and `targetBearing` on each candidate in `ctx.character`. Use radians and the same reference direction for bearings and facing. The cone angle is the full width, greater than zero and at most 2π. For example, a width of 0.6 includes bearings within 0.3 radians of the facing.

`TargetDirectionEnemy(facing)` or `TargetDirectionFriend(facing)` starts or replaces a search. A second argument overrides the width. `TargetDirectionFinished()` selects the nearest eligible unit in the cone at that time. Units without bearings are skipped. No match leaves the target unchanged. Replacing input cancels the search. Without the explicit width these calls stay unresolved.

Use `ctx.character` with `nameplates[i].forbidden=true` for restricted plates.
Pass true to `C_NamePlate.GetNamePlates` to include them.

On Era, set both `location.canGlide` and `location.gliding` to false, then change both to true. Two consecutive complete, consistent boolean pairs exercise the capability and movement listeners. Missing values cause no transition. The glide API stays unavailable.

On Forever,
`location.gliding=true` implies `canGlide`. Use `ctx.state` with
`delves.activeTier` and `delves.eligible` keyed by unit for party changes.
Set `delves=false` to end the session.

On both clients, `AcknowledgeSurvey` clears a matching single survey in
`player.webTicket`. Supply `player.reportSubmittedGUID` for one report notification.
On Era, set `majorBonuses`, `minorBonuses` and `earlySpells` on talent tabs or
pet and inspected specializations. Supply `pet.talentLevels` for progression.
An inventory item's `statDeltas[secondLink]` supplies that ordered comparison.
On Forever use `traits.covenantSanctum` for `currentTalentTreeID` and `sanctumType`,
`traits.covenantPreviews[responseID]` for choices and `location.archaeologyFind`
with `numFindsCompleted`, `totalFinds` and `researchBranchID` for one find.

### Roster, recipe and quest fixtures

For Era season comparisons, set `pvp.previousArenaSeasonUsesTeams` independently of `pvp.arenaSeasonUsesTeams`. To test an offline member filter, enable teams, supply `arenaTeams` and set `pvp.arenaTeamRosterShowOffline=false`. Call `SetArenaTeamRosterShowOffline(true)` and pass `GetArenaTeamRosterShowOffline()` to `GetNumArenaTeamMembers(1,showOffline)` as the second argument. The roster and selection stay unchanged. These booleans use chosen conventions. Omitted values remain unknown.

On Era, set `pvp.arenaSeasonUsesTeams=true` and supply `arenaTeams` inside `pvp`.
Each team has its own `roster`, `captain` flag and `rosterSelection`. Use
`pvp.inspectArenaTeams` for inspected players. Set `craft.open=true` and provide
`craft.slots` and recipes with `invSlot` and `available` to combine slot and
makeable filters. Trade skill recipes accept `itemStats` as ordered text lines.

Era quest watches sort by map and squared distance (`distanceSq`). Moving
watches preserves the log order. Supply an explicit `OFFER` popup for a visible
quest to open its offer. Both clients read `specialItem.charges` (defaults to
count) and `specialItem.showItemWhenComplete`.

On both clients, set `specialItem={id=9,cooldown=30}` on a quest. `UseQuestLogSpecialItem(index)` uses the visible log index. Check `GetQuestLogSpecialItemCooldown(index)` and `BAG_UPDATE_COOLDOWN`. The simulator ignores out-of-range items and active cooldowns. This does not establish permission to use the item in game.

For legacy talent intent, supply `ctx.character({talents={legacyActions={learnResult=true}}})`. Inspect `ctx.character().talents.legacyActions.requests` for ordered rows such as `{"PickupTalent",11}`, `{"RemoveTalent",11}` and `{"LearnTalents",33,22}`. Forever also records `{"RemovePvpTalent",42}` and `{"LearnPvpTalents",33,22}`. For `LearnTalents`, set `learnResult=false` to test rejection. Without a result that call stays unresolved. The legacy PvP batch needs only `legacyActions={}` and one or more positive integer IDs. It records intent only, returns no simulated outcome and limits confidence even when `learnResult` is set. Use the separate `LearnPvpTalent(id, slot)` fixture for slot selection. A new talent snapshot or reload clears the trace. The simulator does not move the cursor, spend points or change ranks for these requests.

On both clients, pass `cooldownViewer` to `ctx.state` to load a catalog or
change a spell override. Use `cooldownViewerHotfix` for a replacement catalog.
Change `transmog.sources[id].isCollected` between snapshots to add or remove a source.
Change `pet.specialization` from one tree name to another with the same pet GUID
in `ctx.character` to notify specialization listeners. Forever also accepts
changes to explicit `pet.selectedSpec` or `pet.specID`.

On Forever, changes to `contentTracking.tracked[Enum.ContentTrackingType.Achievement]`
notify achievement listeners. Set `lootHistoryEncounter` to an ID in
`lootHistory.encounterInfos` to select an encounter.

On both clients, supply `bonusRoll.started=true`
or a `bonusRoll.result` with the documented result fields to simulate incoming
notifications. These notifications do not award loot.

On Era, give each `talents.tabs` entry an explicit `role`. Replace the snapshot
with the same active group and a different highest-spending tree to exercise
`TALENT_GROUP_ROLE_CHANGED`. Both roles must be present and different.
A `selectedSpec` override suppresses this comparison.

### Pet battle and challenge fixtures

On either client, start a simulated pet battle with `ctx.state({ petBattle = { [1] = { active = 1 }, [2] = { active = 1 } } })`. Replace the snapshot with `openingDone = true`, then change a team's active index and set `playbackRound` to the completed round number. Set `over = true` for the result screen and `petBattle = false` to close. Choosing an action does not resolve the round. Both clients also accept `scenario.jailersTowerTypeNames` keyed by run type.

On Forever, use `ctx.character({bags={[Enum.BagIndex.CharacterBankTab_1]={bankFlagSlot=1}}})` before changing a flag with `C_Container.SetBagSlotFlag`. The listener receives `BANK_BAG_SLOT_FLAGS_UPDATED(1)` immediately and can read the new flag. Repeating the same value stays silent. Choose a positive integer slot for a character bank tab. The example slot is synthetic. Omit the mapping to keep `BAG_SLOT_FLAGS_UPDATED`.

On both clients, use `ctx.state({ textures = { atlases = { ["Missing-Icon"] = false } } })` to test missing artwork. For an unrecorded name marked this way, `C_Texture.GetAtlasInfo` returns no values, `GetAtlasExists` returns false and `GetAtlasElements` omits the name. Recorded atlases take priority. Other unrecorded names keep the 16 by 16 fallback.

On Era, `ctx.state` accepts `textures.kits[id]` for stock atlas formatting. Use `ctx.character` to map keyring button numbers to unique inventory slots in `bags[KEYRING_CONTAINER].inventorySlots`. Set `pvp.season` and `pvp.previousArenaSeason` separately. Team queries need `arenaSeasonUsesTeams = true` and [indexed team and roster rows](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_arena_teams.lua).

On Forever, use these optional snapshots.

- Open the receptacle with `challenge.frameOpen = true`. Supply `keystone.mapID` and `level`, then call `C_ChallengeMode.SlotKeystone()` and `StartChallengeMode()` on the same namespace. Change `challenge.active.deaths` on the same map. Replace the active run with `completion` containing the matching mapChallengeModeID and level. Use the challenge API for a reset.
- Supply `progression.covenantID` and matching `covenants` rows keyed by their ID field. Requesting callings returns the active row's explicit `callings` slots next frame. Supply exact conversions in `progression.levelSquish.player[oldLevel]` or `followersByCap[cap][oldLevel]`. Use `scenario.jailersTower` for level, groundFloor and lockedLayers messages.
- Supply `runeforge.powers[id]` with slot names in state. Put `runeforge` flags legendary, maxLevel, validBase and a cost list on the exact inventory item in the character fixture.
- Set `player.canPortGraveyard` independently of ghost state. Set `quests.mapActionSpell` to a known spell with targetQuestIDs. For follower targeting, supply `garrisonTarget.followerCastResults` by follower ID.
- For simulated guild controls, supply `discord.refreshedServers` with name and linkableChannels. The fixture requires an enabled and authorized guild leader or officer. Refresh servers, request channels, then link by index. Changes stay local.

### Client service fixtures

On both clients, set `ctx.state({ account = { save = { enabled = true } } })` before calling `C_AccountServices.SaveAccountData()`. A second request while busy fails. Supply the next save snapshot with `result = Enum.AccountExportResult.Success` and string fields `outputFolderPath` and `outputFilePath`, or an error result. Only an active request produces a completion. These are fixture strings. No files are written. Reincarnation calls retain the four character fields until stopped, without logging out or changing the character.

Both clients read `ctx.character` fields `quests.maxRewardCurrencies` and `specializationNames` on spellbook entries or pet actions. Era also reads `rewardTalentPoints` and `rewardCurrencies` on the current quest, and `x`, `y` and `poiObjective` on logged quests. Set `talents.clearInfo` with a cost and optional resourceName, count, texture and spellID. Era petition state accepts `itemPrices` by ID and `filled`.

Forever character snapshots support these fields.

- Supply `rewardSkill.points` and `rewardSkill.skillLineID` on the current quest. Set `trade.playerCurrencyChanged` or `trade.targetCurrencyChanged` to signal a currency change without inferring amounts.
- On a spellbook entry, set `garrisonTarget` with equipmentName, followerTypeID and followerAbilities keyed by follower ID, or set `mission = true`. Queries follow the pending spell until targeting stops.
- Supply `discord` with independent enabled, voiceEnabled and authorized flags, userID, userNames by numeric ID, displayNameType, linkedServerName and linkedChannelName. Each servers row has a name and optional channels list. An omitted list means unavailable. An empty list means ready. The separate stream setting comes from `guild.discordStreamSeparate`. Use fictional identities. No network requests run.

Forever state snapshots support these fields.

- Set `weather = { type = Enum.WeatherType.Rain, intensity = 0.5 }`. A boolean `dielCycle` overrides the clock's day flag. Changing the visible `scenario.tieredEntranceSpells` list refreshes the tracker.
- To test Forever trophy calls without opening the excluded panel, use `ctx.state({garrison={monument={selectedID=21,trophies={{id=21,name="First",lockCode=MATCH_CONDITION_SUCCESS}},listResult=true,selectionResult=true,saveResult=true}}})`. Each optional result supplies a success or failure callback for the corresponding request. Omit it to leave the request unresolved. Index the list from one. Use trophy IDs for preview and selection. A row can supply a numeric `lockReason`. Locked previews change only `previewID`. Revert restores the saved appearance. Only an unlocked save with a true result changes `selectedID`.
- Under `garrison`, set `landingPageShown`, `atMissionNPC` and `missionNPCFollowerTypeID`. Increase `shipmentsReceived` between snapshots for one receipt callback. Add an available mission with a new missionID, followerTypeID and `isRandom = true` to an existing missions list to announce it.
- Supply `progression.partyPoses` with partyPoseID, mapID, presentation fields and optional hasExtraAction. Ambiguous lookups return nil.
- Set `locale.sortKeys[localeID][strength][text]` to collation bytes without a zero terminator. A locale context uses its own keys. Comparisons use supplied keys when both texts have one.

### Campaign, collection and arena fixtures

On both clients, `ctx.state({ barber = { open = true } })` starts a visit. Keep `open` true when replacing options during the visit. Use `barber = false` to close or call `C_BarberShop.Cancel()` and advance a frame.

In `ctx.character`, set `pvp.mapIconScale` to a positive number. Changes to `pvp.arena[i].crowdControl.startTime` or `duration` notify arena cooldown listeners. Set `pvp.spectator = true` to receive per-unit updates too. Era accepts `quests.maxDailyQuests` independently of quest log size.

Forever accepts these additional character fields.

- Set `quests.campaigns[id].lore` to an ordered list of `{ text = "Chapter", isHeader = true }` rows. Requesting lore returns the list through the campaign event. An empty list sends an empty reply. Omit the field for no reply.
- Supply `talents.activationSpells` as spell IDs and `talents.tabs[index].talents` as rows with an ID, tier and column for specialization queries.
- Set `pvp.readyCheck = { shown = true, info = info }`. Include `numPlayersAccepted`, `numPlayersDeclined`, `totalNumPlayers` and a `roles` list with `role`, `totalRole`, `totalAccepted` and `totalDeclined`. Hide with `shown = false` and optional final info.
- Supply `pvp.rewardPacks[id]` with item IDs in `items`, `currencies` rows with `currencyType` and `quantity`, copper in `money`, and a title ID in `title`. Key `pvp.rewardPackTitleNames` by title ID. See [dungeon cap fields](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_reward_packs.lua) for `lfg.dungeons[id].rewardCap`.

In Forever `ctx.state`, supply `account.alliedRaceAbilities[raceID]` rows with name, description and icon. Set `lootJournal.setsByClassAndSpec[classID][specID]` to rows with setID, itemLevel and name. Use zero for an unspecified class or spec. Set `lootJournal.itemsBySet[setID]` to rows with itemID, icon and invType. Supply `perksActivities.tags`, `themePrefix` and `pendingIDs` for activity queries. Clearing pending completions preserves progress. These fixtures do not open the journal or enable the vendor.

### Interaction and world fixtures

On both clients, use `ctx.character` to supply an absolute `player.classTrialLogoutAt` on the GetTime clock, an explicit `pvp.numArenaOpponents` independent of known specs, or a new positive `player.impulseID`. Change a rune’s boolean `ready` between snapshots for a power update. Era also reports changes to its numeric `type`.

- Set `ctx.state({ itemText = { pages = {"Text"}, translationDelay = 2 } })` to delay readiness by two seconds. Closing or replacing the book cancels the old notification.
- For a matching row in `guild.challenges`, set `ctx.state({ guildChallenge = { challengeType = 2, currentCount = 2, maxCount = 3, goldAwarded = 500 } })`. The count advances once. The fixture leaves balances unchanged.
- Use `ctx.character({ itemNotifications = { enchanted = { successful = true, enchantedItem = { equipmentSlot = 16 } } } })` for an enchant report. The location can also be a bag and slot or absent. Forever accepts `itemNotifications.changed` with `previousHyperlink` and `newHyperlink`. These messages report outcomes without rewriting gear. Forever’s `lootNotifications.cancelAll = true` clears active rolls before notifying listeners.

Forever supports additional state in `ctx.character`.

- For `interaction.type = Enum.PlayerInteractionType.IslandQueue`, supply `maxGroupSize` and `difficulties` rows with `difficultyId` and `previewRewardQuestId`. The island queue, Chromie Time, item interaction and contribution close methods each close only the matching interaction.
- During a ContributionCollector interaction, `Contribute(id)` marks an active contribution pending if its configured result is Success. Supply the next `quests.contributions[id]` snapshot with `hasPending = false`, a result and the ID still in `quests.activeContributions` to deliver completion. The fixture does not award rewards or spend currency.
- Supply `location.closestObjects[id] = { x = .1, y = .2, distance = 3 }` for object positions. Changing a quest’s `waypoint`, `player.pvpName`, `talents.selectedSpec` or bank tab slots notifies listeners. Use `Enum.BagIndex.Characterbanktab` and `Enum.BagIndex.Accountbanktab` as bag keys.

### Tooltip and collection updates

When an addon calls `C_Item.GetItemInfo` or its Era alias, Level 9 checks the entire result against the recorded return count and nil positions. If a recorded value is missing after replay, the call appears under `chosenDefaults` and confidence cannot exceed PARTIAL. This applies even if the addon reads only the name. Lua cannot identify which results the caller uses. Recorded nils, zero, false and empty text are valid. The item description comes from the published item table of the same build. Every bundled Era item is complete. On Forever, 15,862 of 20,294 are.

Level 9 uses the recorded stack limit and unit sell price when available. To test resale on both clients independently of recording coverage, use `ctx.character({merchant={}, money=0, bags={[0]={slots={{id=2589, count=3, sellPrice=13}}}}})`. Selling this stack pays 39 copper. Set `sellPrice=0` to make an item unsellable.

A merchant row’s `price` is the purchase cost. Supply `sellPrice` for the resale value per unit. Without a supplied or recorded resale value, the simulator treats an existing bag item as unsellable and estimates a newly purchased item’s value at one quarter of the listed price, rounded down. When addon code relies on either assumption, the report lists the call under `chosenDefaults` and limits confidence to PARTIAL. Buying alone does not use the estimate.

An explicit `maxStack` on a bag row overrides the recorded limit for that stack. The recorded reagent flag for 2589 is false on Era and true on Forever.

To exercise a failed Level 9 item load, look up `C_Item.GetItemInfo(999999999)`, call `C_Item.RequestLoadItemDataByID(999999999)`, then use `ctx.advance(0)`. Expect `ITEM_DATA_LOAD_RESULT` followed by `GET_ITEM_INFO_RECEIVED`, both with success false. The simulator treats unrecorded IDs above 9999999 as missing. This cutoff is a test convention.

At level 9 a tooltip request for an item in `uncachedItems` schedules `TOOLTIP_DATA_UPDATE` with a nil data instance ID when the item becomes readable. Requests for the same item before `ctx.advance(0)` share one notification. On Forever, `ctx.state({ tooltipData = { worldCursor = { id = 3, name = "Chest", anchorType = Enum.WorldCursorAnchorType.Cursor } } })` reports a hover. Clear the area to report departure.

- On both clients, change `player.portraitRevision`, `player.guildInviteDeclineEnabled`, a faction’s `value` with the same `id`, or a spellbook entry’s `useCount` through `ctx.character`. The updated spell count is available during the callback.
- An active battlefield queue or match changes battlefield status. In `ctx.state`, change a spectator’s `commentator.teams[i].players[j].cooldowns` with `spectating = true` and a `unitToken` on the player. Forever also reports changes to enabled Quick Join groups under `ctx.character`’s `social.groups`.
- On Forever, compare successive `ctx.state` snapshots of `contentTracking.entries` and `contentTracking.targets`. Changing `traits.trees[id]` through `ctx.character` reports the affected tree.
- For `ctx.state` incoming chat, a positive `confirmNumber` on an outgoing whisper creates a pending cautionary message. Use `QUEST_BOSS_EMOTE` for a warning with text, player name, display time and sound flag. Use `CLEAR_BOSS_EMOTES` alone to clear warnings.
- Forever accepts [explicit loot notices](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_loot_notifications.lua) in `ctx.character({ lootNotifications = ... })`. Each submission delivers the specified encounter loot, disenchant confirmation or main spec roll notice. Rolls and inventory stay unchanged. Coverage reports these as inbound messages.

### Login and world updates

At level 9 each login and reload sends `BINDINGS_LOADED` after `VARIABLES_LOADED`. The first positive clock advance sends `FIRST_FRAME_RENDERED` after the first frame’s updates. A zero-second timer drain leaves it pending. If you fire the event yourself first, the runner skips its automatic delivery. The exact order is simulated.

Use these fields with `ctx.character` on both clients.

- Change the spell IDs in consecutive `player.companions.MOUNT` or `CRITTER` catalogs for learned and unlearned notifications. With `pet.dismissDelay` in seconds, `PetDismiss()` reports the delay. Replacing the pet cancels its removal.
- Supply a missing name for a service with the same `spellID` in an open trainer’s `services` list. The notification runs after the name becomes readable. Merchant item links use the filtered vendor list. On Era, `StopTradeSkillRepeat()` clears pending recasts.

With `ctx.state`, add or remove IDs in `worldTimers` for timer start and stop events. On either client, initialize `petJournal.pets` before adding a collected `petID` to trigger `NEW_PET_ADDED`. Initial and repeated snapshots stay silent.

On Forever, use `ctx.state({petJournal={legacySummonError={errorType=17, message="Unavailable"}}})` to test a legacy `SummonRandomCritter()` call. Advance one frame to receive `UI_ERROR_MESSAGE`. The example values are synthetic. The summoned pet stays unchanged. Omit the error to keep the default response.

On either client, `ctx.state({ adventureMap = { followerTypeID = 2 } })` sends `ADVENTURE_MAP_OPEN`. Each `ctx.state({ archaeologySurvey = { numFindsCompleted = 2, totalFinds = 6, researchBranchID = 12, successfulFind = 1 } })` reports one survey outcome. Update digsite progress separately.

On Era, set `ctx.state({ archaeologyOpen = true })` then `ctx.state({ archaeologyOpen = false })` to send `ARCHAEOLOGY_CLOSED` once. These Era fixtures exercise listeners only. They do not open panels or install map and research APIs.

Forever also accepts these fixtures.

- Use `ctx.character` with `player.handheld` for device type. Supply `location.navigation.frameName` for an existing named frame. Set `reachedWaypoint` to a boolean to report arrival.
- Use `ctx.state` with `scenario.iconsByMap` for map changes and `scenario.steps[id].spells` for the active step’s spell changes.
- Set `archaeology.canScan` for survey availability. Use `CloseResearch()` after selecting a project to exercise closure.

### Camera and character fixtures

On both clients, `ReplaceIconTexture(asset)` stores the requested file ID or path on one model preview. In harness tests, read it with `H.state9.modelIconTexture(model)`. Selecting or clearing the model resets the request. Check the rendered icon in game.

Both level 9 clients read camera data from the selected model. This example supplies the pose for camera 2 and an affine transform for the current model pose.

```lua
ctx.character({ screen = { models = { displays = { [77] = {
    cameras = { [2] = { position = {3,4,5}, target = {0,0,1} } },
    cameraToModel = { {0,-1,0,1}, {1,0,0,2}, {0,0,2,3} },
} } } } })
local model = CreateFrame("PlayerModel")
model:SetDisplayInfo(77)
model:SetCamera(2)
model:RefreshCamera()
```

Refresh reads the selected pose. Each matrix row multiplies x, y and z and adds its fourth value. Supply the final transform for the pose under test. Missing geometry still records a typed default. Forever also accepts `CreateFrameWithOptions` with a frame type, name, parent, ID, hidden flag and list of inherited templates. Addons cannot request forbidden frames.

Use `ctx.character` to exercise these state changes.

- On both clients change an item ID or GUID in equipment slots 16 or 17 for one weapon update. Set `achievements.available` to true for list arrival. Use `talents.failedLearn` with `"talent"` or `"pvp"` and `talents.involuntarySpecChange` with `"player"` or `"pet"` for the corresponding notifications.
- Era reads `equipment[slot].gems` or the item link and `player.companions[kind][index].cooldown = { start = 1, duration = 30 }`.
- Forever reads item `bindType`, sparse `traits.pvpTalentSlots` and `traits.pvpTalentInfo`. Change a vignette’s boolean `onMinimap` while retaining its `vignetteGUID` in `location.vignettes`.
- Forever contribution fixtures use `quests.contributionCollectorsByMap[mapID]` for pins, `contributionsByCreature[creatureID]` and `activeContributions` for ID lists. Rows in `quests.contributions[id]` accept `name`, `description`, `orderIndex`, `state`, `appearanceByState`, `atlases`, `buffs`, `result` and `hasPending`. See [fixture shapes](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_contribution_data.lua).

Forever delivers the latest achievement search update on `ctx.advance(0)`. Clearing the search cancels the update. In `ctx.state`, complete an existing criterion in a scenario step with `isBonusStep = true` to receive `CRITERIA_COMPLETE`.

### Trade warnings and character data

At level 9, set these fields with `ctx.character`. Both clients support them unless marked Forever.

- Set `trade.canBecomeBoundForTrade` to a boolean to report an enchant warning change. Forever also reads `canLoseTransmog = true` and `link` on a player trade item.
- Change `guild.tabard` or `guild.tabardFiles` to notify listeners. Set `player.tabardInfo` with paths for `backgroundUpper`, `backgroundLower` and `emblemUpper`. During a guild tabard vendor interaction, `interaction.tabardPreview` supplies upper and lower textures such as `upperBackground`, `lowerBorder` and `upperEmblem`.
- Set a unit’s `visible` flag, or report a talent reset with `talents.involuntaryReset = "player"` or `"pet"`. Profession rows accept `specializationIndex`, `specializationOffset` and optional `skillLineName`.
- Set `input.alternateLanguage = "KOREAN"` to toggle individual edit boxes between ROMAN and KOREAN. Named color tags leave the source text intact and add no width.
- Forever reads `questItemRanges[itemID]` on the target unit. False marks a compatible item outside range. Omit incompatible items. Set `quests.contributions[id]` with `rewardQuestID`, `awaitingRewardQuestData`, and the applicable `currencyID` and `currencyAmount` or `itemID` and `itemCount`.
- On Forever, start a roll on a loot slot with `masterRoll = { rollID = 7, timeLeft = 90 }`. Calling `CancelMasterLootRoll(slot)` removes the active roll and leaves the item.

On either client, `C_SharedCharacterServices.QueryClassTrialBoostResult()` sets `ctx.state().characterServices.trialBoostResultRequested`. It does not grant a boost. On Forever, supply `ctx.state({characterServices={upgradeTiers={[2]={unlockAll=false,spells={13,71},name="Trial",talentTier=0}}}})`. The tier query returns those four fields in order and copies the optional spell list.

On Era, set `account.suppressedProducts` in `ctx.state` and `rewardArenaPoints` on an offered quest in `ctx.character`. Both take nonnegative integers. Missing values stay unresolved. Inspect `ctx.state().worldCountdownRequest` after a countdown query for the requested timer type. No countdown starts.

For Forever upgrade queries use `ctx.state({ characterServices = { upgradeExpansionLevel = 10, showUpgradeBanner = true, demonHunterAvailable = true } })`. These values describe the test account only.

### Companion and interface state

On both clients, use `CallCompanion("MOUNT", 1)` or `CallCompanion("CRITTER", 1)` with a [companion catalog](#client-data-and-diagnostics). Add `mountID` or `petID` to a row to share eligibility and selection with the corresponding journal. The journal controls active state for linked rows. Use `DismissCompanion` with the type to clear selection.

Use `ctx.character` to supply these client fields.

- Set `player.is64Bit`, `supportsClipCursor`, `fixedTimeStep` and `tournamentRealm` independently. Set `player.parentalKickAt=GetTime()+60` for a countdown. It stops at zero without disconnecting. The script warning preference does not enable script execution.
- Set `talents.tabs[i].spells={{spellID=101,level=10}}` or use `pet.specializations` and inspected unit `specializations`. Inspection requires a matching ready request. Use `pet.actions` for pet spell pickup and `casting[unit].empower.minHoldTime` for an empowered channel.
- Supply `lfg.legacySearch` with `joinedID`, `totalResults` and `results`. Each result has `name`, `level`, `areaName`, `className`, `comment`, `partyMembers`, `bossKills` and `gearRating`. Optional `party` and `encounter` rows describe members and encounter progress. Use `lfg.searchFailure` for a failed search.
- Change `pvp.warGameInviteSent` to a new sequence number or supply `pvp.warGameReply={guid="Player-1-2",name="Scout",accepted=true}`. Forever accepts a numeric `pvp.season`, separate `seasonRewards`, `previousArenaSeason` and `player.seasonDisplayID`.

Use `ctx.state` for the following shared settings.

- Change `immersiveInteraction` between true and false. Set `systemVisibility` by `Enum.UISystemType` and `limitedInput` by `Enum.LimitedInputType`. Use `interfaceArtFiles` for an ordered list of paths. Supply exact curve samples such as `gameCurves={[12]={[0.5]=42}}`. Missing points use the fallback without interpolation.
- Set `account.save` fields `enabled`, `locked` and `inProgress` to test status queries. These values do not initiate a save.

On Forever, set `ctx.character({player={npeRestricted=true}})` and register for `TUTORIAL_COMBAT_EVENT`. Send `ctx.state({tutorialCombat={effect="SPELL_AURA_APPLIED",destGUID="Creature-0-1-2-3-504-ABC",spellID=22}})`. The event has no arguments. During delivery, `C_Tutorial.GetCombatEventInfo()` returns the effect at position 2, the target GUID at 8 and the spell ID at 12. Other positions are unknown. Also supported are `SPELL_AURA_REFRESH` and `SPELL_AURA_REMOVED`. No ordinary combat log entry is required.

On Forever, supply `ctx.state({playerSwing={swingDuration=2.5,swingType=Enum.PlayerSwingType.OffHand}})` once per swing. Change `inputInterfaceStyle` between `Enum.InputDeviceInterfaceType.Gamepad` and `Mkb`. Supply `cooldownViewer={[8]={spellID=20}}`, then set `overrideSpellID` on that row to test the override callback. Change `ctx.character` field `traits.bySpec` to refresh saved loadouts. Set `ctx.state({tutorialArea="leaving"})` before returning to or abandoning the tutorial. The decision is recorded locally.

### Client data and diagnostics

Use `ctx.character` on both clients to supply these snapshots.

- For nested callbacks, set `player.eventCPU={ms=7,calls=2,ids={BAG_UPDATE=41},profiles={[41]={totalElapsedTime=7,numExecutedHandlers=2,slowestHandlerName="Inventory",slowestHandlerTime=5}}}`. Supply event IDs and profile indices independently. A nested callback restores the previous event on return. `ResetCPUUsage()` clears the samples.
- Set `player.canUpgradeExpansion` and `player.regionSellsExpansions` independently. Supply `player.companions.MOUNT` or `CRITTER` rows with `creatureID`, `name`, `spellID`, `icon` and `active`. Set `achievements[id].numRewards` for the count. A positive reward item ID alone implies one reward.
- Set `player.gmQuickTicketEnabled`, `gmQuickTicketThrottled` and `gmItemRestorationEnabled` for ticket status changes. Use `gmClient=true` and `gmPlayerInfo[name]` for a player information reply. A matching `surveyDeliveryMoment` supplies one survey. Advance one tick for replies.
- Change `location.wmoChunk` or `location.farsightFocus` for world notifications. Change a channel's `count`, `roster` or moderator status, or set `channels.passwordRequests={"Private"}`. Leave notifications use the prior display index. Changes to an existing `social.bnet` friend use the new index.

Use `ctx.state({modelInfo={fov={default=90,min=60,max=100}}})` for camera limits in degrees. Supply `ctx.state` with a `console` record containing optional `collections`, `scripts` and `colors` indexed by ID. A collection has a name, optional unique tag and ordered elements with either `collectionID` or `consoleScriptID`. Script records contain `name`, `help`, `params`, `script` and `isLuaScript`. Scripts remain inert. Colors use `r`, `g` and `b` between zero and one.

On Forever, use `location.closestUnits[creatureID]={x=0.3,y=0.5,distance=12}` and unit fields `alliedRace`, `heritageArmorUnlocked` and `mouseoverHighlight`. Set `social.legacyFriends`, `friendsListEnabled`, `friendTagsEnabled` and `titleFriendCustomNamesEnabled` to exercise service changes. An archaeology race's `current.artifactIndex` identifies its active project. Map counts use the configured dig sites.

For Forever item selection, use `ctx.state({itemInteraction={info={titleText="Convert"},spellID=191,charge={newChargeAmount=2,rechargeRate=86400,timeToNextCharge=20}}})`. Set the item's `conversion.currencyCost={currencyID=160,amount=12}` or `conversion.valid=false`. Selecting the same location twice clears it. This fixture does not perform a conversion.

### Client prompts and research

On both clients, add `playerName`, `displayTime` in seconds and `enableBossEmoteWarningSound` to an incoming `RAID_BOSS_EMOTE` or `RAID_BOSS_WHISPER` chat line to receive a separate warning. Omit all three for chat alone.
For informational text, use `ctx.state({incomingInfo={id=LE_GAME_ERR_QUEST_ACCEPTED_S,args={"Errand"}}})`. The harness resolves the message in the selected client's strings.

To test a timed spell prompt, set a `player.spellConfirmations` row with `live=true`, `spellID`, `confirmType`, `text`, a positive `duration` and numeric `currencyID`, `currencyCost`, `difficultyID`, `displayItemID`, `itemContext` and `treasureContextLevel`. Advance the clock to time out an unanswered prompt. Forever also accepts `journalInstanceID` and `journalEncounterID`.
For a completed battleground on either client, supply both team totals and the maximum. The existing `UPDATE_BATTLEFIELD_SCORE` callback can then read `GetBattlegroundPoints(0)` and `GetBattlegroundPoints(1)`.

```lua
ctx.character({ pvp = { match = {
    kind = "battleground", state = Enum.PvPMatchState.Complete, winner = 0, duration = 72,
    teamPoints = { [0] = 2000, [1] = 1990, maxPoints = 2000 },
} } })
```

Team 0 is Horde and team 1 is Alliance. The example supplies the totals. Set a score to zero for a shutout. An incomplete pair fails fixture validation. Omit `teamPoints` to keep the original two numeric defaults. The simulator never derives scores from the winner.

An addon read of these supplied scores records `inferred.GetBattlegroundPoints` under `chosenDefaults`. This limits confidence to PARTIAL and keeps the required scenario conditional. The caller establishes how the addon uses scores. The scored match response remains unknown.

For a war game, set `pvp.warGameInvite={challenger="Rival",mapName="Gulch",timeout=20,tournamentRules=false}`. The reply records a decision. Supply match state separately.

Forever supports these additional fixtures.

- For an innkeeper, set `player.pendingBindLocation` and `interaction.type=Enum.PlayerInteractionType.Binder`. Confirm the interaction to change the bind location. Era uses `ConfirmBinder()`.
- Supply `ctx.state({bindConversion={bagID=0,slotIndex=1}})` for an existing bag item. Conversion affects only that item. Cancellation or replacement invalidates the selection.
- Set `ctx.state({archaeology={races={{id=12,name="Fossil",currencyAmount=25,current={name="Sample",cost=30}}}}})`. Select the first race with `SetSelectedArtifact(1)`. Use `historyAvailable=true` and a race's `artifacts` list for past projects. The fixture models progress and close events. It does not solve projects on a server.
- Set `traits.glyphs.pending={name="Glyph",spellIDs={[10]=true}}` to allow immediate attachment to spell 10. Use `pvp.canUseTalentUI`, `traits.pvpTalentSlots` and `traits.pvpTalentInfo` to check talent choices.
- Use `pvp.worldQueues` rows with a unique `queueID`, a `queueInvite` flag for initial offers and status `confirm` for entry. Supply `queuedTime` and `averageWaitTime` in milliseconds. For dungeon backfill, set `group.lfg=true`, an active `lfg.partyID`, a matching `lfg.dungeons` entry and `lfg.backfill={name="Crypt",id=64,typeID=1}`.
- Supply `quests.mapActionSpell={spellID=51,spellVisualKitID=72}` for the map action query. Set `chatLink` on a monthly activity for its exact share link.

### Account and activity fixtures

On both clients, set `ctx.character({player={expansionTrial=true, expansionTrialRemainingSeconds=90, classTrial=true}, screen={cpuBound=false}})`.
Omit `cpuBound` for an unknown bottleneck. The player flag `gmClient` only selects the role.
Set `player.gmStatus` or `player.webTicket` before calling `GetGMStatus()` or `GetWebTicket()`.
Use a ticket record or `false` for no ticket. Omit the field for no reply. Run `ctx.advance(0)` to receive replies.

Change `social.connected` to test Battle.net connection events. Set `social.disconnectResult` for the result.
Forever adds `social.suppressNotification`. Both clients accept the incoming chat distribution `OPENING`.
Forever also accepts `COLLECTED_APPEARANCE`. Removing a quest fires `QUEST_REMOVED`. Forever includes `isReplayQuest`.
For a ghost, change `location.corpse.inRange`. For a hardcore duel use
`ctx.state({gameRules={HardcoreRuleset=true}, duel={name="Scout", toTheDeath=true}})`.
Use `ctx.state({toasts={{title="Ready"}}})` for queued toasts.

On Forever, use these additional fixtures.

- Set `player.honor`, `honorMax`, `honorLevel` or `traits.activeConfigID` to test changes. Set `clickBindable` on a spellbook spell or pet action. Trainer categorization persists across trainer visits.
- Supply `ctx.state({cooldownGroupBuffItems={{spellID=133,displaySpellID=133,flags=0,isKnown=true}}})` or `ctx.state({levelUpToasts={[10]={{title="Unlocked"}}}})` for copied rows.
- Set `player.travelersLog=true` for callers that check access. Supply `ctx.state({perksActivities={activities={{ID=17,activityName="Test"}}}})` before tracking activity 17.
- Set `ctx.character({splashScreen={canView=true,info={header="News"}}})` before requesting a splash screen. The offline callback runs immediately.
- Set `location.bestUniqueVignettes={[7]="A"}` to select a GUID among unique vignettes with ID 7. The harness leaves ambiguous choices unresolved.
- Keep the same `ctx.state` scenario ID while changing criteria quantities, step ID or completion. Supply `rewardQuestID`, `xp` and `money` on completion. Confirm a pending shard transfer out of combat with `C_PlayerInteractionManager.ShardTransferConfirm()`.

With local UI source, level 9 uses Blizzard's restricted tables and frame handles on both clients. The stock `CallRestrictedClosure` checks reject ordinary addon calls. The loader supplies no privileged compiler. Calling `AddReferencedFrame` or `PropagateForbiddenToReferencedFrames` from ordinary addon code does not change frame protection. Use the existing secure handler fixtures for simulated snippets. These checks do not establish in-game combat security.

### World and communication changes

At level 9, update the same group member's `phaseReason` or the same pet's
`actions` to notify listeners. Include a `castBarID` in a cast record to
preserve it when the cast stops. For Forever party tooltips, set a unit's
`chromieTimeID` and supply `progression.chromieOptions` through `ctx.state`.
A selected option has `alreadyOn = true`. These fields simulate a phase
for the tooltip. They do not establish live access to that phase.

Change a pending channel invitation's inviter, remove a pending Battle.net
invite or change the same guild's `motd` in `ctx.character` to test refreshes.
Use stable channel and member IDs in `ctx.state` for voice changes. Set
`isMuted` or `volume` on the channel and `guid`, `isMutedForAll`,
`isMutedForMe`, `isSilenced` or `volume` on a member.

On Forever, use `ctx.state({ shardTransfer = { deadline = GetTime() + 10 } })`
for the warning. The countdown stops at zero. Supply `shardTransfer = false`
to cancel or `shardTransfer = { transferred = true }` to complete the transfer.

### Layout replay and client settings

At level 9, supply exact import and export pairs through `ctx.state`.

```lua
ctx.state({ editMode = {
    layoutStrings = {
        ["sample"] = { layoutName = "Party", layoutType = Enum.EditModeLayoutType.Account, systems = {} },
    },
    rejectedNames = { Reserved = true },
} })
```

Use a captured string and its matching layout to test real data. The example
uses a synthetic string. Each import returns a fresh copy. Unknown imports
return no values. Unknown or ambiguous exports return an empty string.
Both report missing evidence. This replay cannot generate a new game string.
Name checks use the dialog limit of 30 letters, reject blank names and
honor explicit rejections. Check `ctx.state().editMode.exits` for exit calls.

Use `ctx.character({ buildOptions = { Example = false } })` to distinguish
a disabled build option from an unknown one. The offline binding model handles
jump and screenshot on both clients and radial menu and UI focus on Forever.
The preferred gamepad target records the selection before the refresh callback.
It cannot verify which icon the game renders.

After a window commit, inspect `ctx.state().video.window` for the selected
monitor, dimensions, fullscreen mode, vertical sync and notch mode.
A graphics restart signals `GX_RESTARTED`. Forever records a UI reload request.

For store tests, set `flags.store` and `flags.storeProductGroups[groupID]`
in `ctx.state`. Era reads ordered `account.productChoices` records with an
`id` and a `products` array. Each product has an `id` and an optional
`disabled` flag. Selecting an available product removes the pending choice
in the fixture. Forever reads `account.preferredPlay` with `localeIDs`,
`datacenterLocalityIDs`, change permissions and `changeCooldownDays`.
Advance the clock by zero to deliver queued updates.

### Connections, loot and group rewards

At level 9, set `player.net.protocolHome` and `protocolWorld` to 1 for TCP or
2 for UDP. These values are independent of the IP versions. Omit both for
an unknown connection. Set `talents.hasLootSpecializations` to enable the
loot specialization menu capability. Set `player.reagentsFromBankAllowed`
on Forever to allow bank reagents.

On Forever, give a target a GUID, a distance and
`worldLootObject = { inventoryType = Enum.InventoryType.IndexWeaponType, inRange = true }`.
Change `atMaxQuality` or `isUpgrade` on the same object to notify observers.
Range eligibility comes from the record. A GUID deletion request through
`C_Item.ConfirmDeleteItem` leaves the item in place until confirmation.

Supply `lfg.locks` or a group member's `lfgLocks` before a player or party
lock request. Call `ctx.advance(0)` to receive the reply. On Forever, start
with a `reputation.factions` row with an `id` and a `major` record. Change
`major.isUnlocked` from false to true, then change `major.renownLevel`
to observe both events. A first snapshot only sets the baseline.

### Unit feedback and failed actions

At level 9, set `player.comboTargetGUID` to a unit GUID in `ctx.character`.
Only tokens for that unit return the supplied `player.comboPoints`. Changing
or clearing the GUID signals a new combo target. Omit the GUID for the
original count on all targets.

Set `percentMaxHealthAdjusted` on the player or an existing target to report
a temporary adjustment. For example, use `0.25` for a quarter lost and
`0` to clear it. On Forever, `secrets.health` also protects this event value.
An encounter lifecycle change reports whether a fight is in progress.

Set `player.screenshotFails = true` to receive a failure after the screenshot
starts. On Forever, set `commitFails = true` on an editable record in
`traits.configs` to fail a staged talent commit. The draft stays available
for rollback. Resetting chat windows reports updated settings and redocking
reports a floating window update.

### Combat feedback, inventory events and client scenes

At level 9, use `ctx.state({ combatHit = { target = "player", amount = 42, schoolMask = 4, flagText = "CRITICAL" } })`
to report a hit. Supply `attacker` and `partyKill = true` for a killing blow.
Both unit tokens must resolve. Repeating the hit reports another event.
Health snapshots and combat log history do not imply hits.

With pinned Forever UI source, call `CombatLogInbound.GenerateMessage` with
filter settings and supplied event fields to preview text and RGB values.
See [cast and melee examples](https://github.com/NullStatBonus/wow-checkthat/blob/955245cf46a5fce619d5d17bb3c3ea81d8edb36f/tests/test_level9_combat_log_preview.lua).
The preview does not read protected history or change event access.

Looting an item signals its destination bag. Resizing an open equipped
bag reports the old bag closed. To test a deletion request offline, pick
up a bag item and call `ctx.click("WorldFrame")`. This requests confirmation
and leaves the item on the cursor. To test the Forever popup itself,
register `GameEvent.RegisterCamelotEvents()` before the click. A split
stack has no independent GUID in the simulation.

On Forever, pass an `Enum.ClientSceneType` as `ctx.state` field `clientScene`.
Use `false` to close it. With local source, the minigame scene changes
the UI mode. The stock challenge tracker observes an achievement earned
between two available snapshots and marks its ancestor categories.

### Shop previews and permanent mail copies

With pinned UI source, test store preview visibility, tooltip positions,
catalog visibility callbacks and the top-up and refund panel requests.
The panels preserve local selections and handle escape. They do not
contact a service. Forever also supplies gamepad focus and carousel helpers.

For a permanent letter, give an inbox row `text`, `takeable = true` and
`textCreated = false`. Call `TakeInboxTextItem(index)` with a free bag
slot. With delayed server responses, call `ctx.settle()` before inspecting
the bag. Use the resulting Plain Letter to read the saved text. A full
bag leaves the original available for another attempt.

### Token dialogs and shared quests

Use `ctx.state({ tokenMarket = { enabled = true, price = 70000, priceLockDuration = 10 } })`
to request a simulated sale with `C_WowTokenUI.StartTokenSell("Item-1")`.
The price is in copper. Set `guaranteedPrice` to override the quote or
`sellError` for a refusal. Forever reads `displayInAH` separately.
With pinned UI source, the stock dialog handles confirmation requests,
auction close and quote expiry. Supply the lock duration in seconds.
No items or money change hands. For balance text, provide `balanceAmount`
and `currency = { regionID = 1, formatShort = "$%s" }`. Private text
formats are approximate. Use `subscription` and `minutesRemaining` for
the game time preview.

Supply `quests.sharedQuest = { id = 413, title = "Shared Errand", name = "Guide", level = 20 }`
in `ctx.character` to request confirmation. Repeating a pending offer is
silent. A replacement quest snapshot without the offer withdraws it.
`ConfirmAcceptQuest()` consumes the pending offer once. Set `level` on
each available or active giver row. An active row can use its logged
quest for the level and completion flag.

### Quest progress and player queries

Keep quest IDs stable across `ctx.character` snapshots. Objective changes notify quest watchers. Completing a quest marked `isAutoComplete` sends its ID once. Era treats a watched row as a hard watch unless `hardWatched = false`. Forever accepts `isStory`, `isBreadcrumb`, `expansion`, `poiBlobCount` and `hasLocalPOI` on logged and offered quests.

Changing `location.maps[id].explored` or `pois` refreshes the corresponding layer. Forever reports map changes between explicit map IDs. Spellbook icon and text changes use stable spell IDs. Set `spellbook.overrides[baseID]` to the replacement ID. Forever reports both IDs when the replacement's `useCount` changes.

Set `input.gamepad.devices` to a map of numeric IDs to device records. Adding or removing a device changes connection state. To test pet action availability, change `usable` in the same slot and keep the pet GUID stable.

Set `social.bnLogin` separately from connectivity and `group.raidMarkerSystemEnabled` for the marker availability query. Use `submerged` on unit records. Era tracks the melee target between attack and stop. Forever checks `vehicleAimAngleAdjustable` and `vehicleAimPowerAdjustable` while the player controls a vehicle.

### Storage and inspect fixtures

At level 9, set `mail.open` to show or close the mailbox. Changing draft money, clearing a draft or completing a paid send refreshes money listeners. A failed send retains the draft. Change `trade.targetMoney` or `trade.targetItems[slot]` for recipient updates.

Resize a bag to refresh container layout. Personal bank slots use bag `-1`. Drain queued pickup and drop events with `ctx.advance(0)`. Era bank filter callbacks use the bank button number. Guild bank callbacks follow feature availability. A broken item reports an inventory alert until repaired.

Supply `pvp.inspect` with `session`, `yesterday` and `lifetime` honor records. Era also reads `thisWeek`, `lastWeek` and `lastWeek.standing`. Set `pvp.inspect.progress` and `pvp.honor.progress` independently from 0 to 1. Forever reads `honorLevel`, `honorCurrent` and `honorNextLevel` from the inspect record.

Set `achievements.available = true` in the character fixture to enable the achievement UI query. `GetAreaText()` follows the zone and `GetLocalGameTime()` follows the simulated UTC clock.

### Unit transitions

At level 9, change `player.moving`, `displayID`, `phaseReason`, `incomingRes` or `powerBarID` to test movement, model and portrait refresh, phase, resurrection and alternate power callbacks. Keep a target’s GUID stable when changing its `targetable` flag. Use `player.actionBar.bonusOffset`, `override` and `extra` for bar changes. Change `usable` or `noMana` for the same action in a slot. Change `cooldowns.spells[id].charges` for charge updates.

Use `ctx.combat(true)` and `ctx.combat(false)` to exercise `PLAYER_IN_COMBAT_CHANGED`. A separate `player.combat` fixture keeps the player in combat until both sources clear. Supply `player.vehicleEntry` to observe entering and entered callbacks with the same vehicle data. Toggle `player.stealthed` to refresh stealth listeners.

Keep a group member’s GUID stable when changing `outOfRange` or `otherParty`. The callback uses the member’s current roster slot. Use `UnitSetRole` for role changes. Keep the pet GUID stable when changing `totalPoints` or `usedPoints`.

Set `pvp.arena[i].specID`, `pvp.timerMS` and `pvp.honor.lifetime.honorableKills` to exercise arena preparation, timer and kill callbacks. Era reports changes to player health and `pvpRank`. Forever reports changes to `chargedPowerPoints` and the PvP flag.

At level 9, `ctx.character({player={realmOffsetMinutes=-60, serverLocalOffsetSeconds=-21600}})` shifts the game clock and current calendar back one hour and the server-local timestamp back six hours. Both offsets default to zero and accept whole units within two days of the virtual clock. Local time and the server epoch stay unchanged. Use these offsets to test midnight or a month change.

For a breath timer, set `mirror = { { timer = "BREATH", value = 30000, maxvalue = 60000 } }`. Set `paused = 1` on that row to pause it. Clear the list to stop it. To reproduce a start callback that differs from the slot, supply `startValue` and `startScale`. These fields affect only `MIRROR_TIMER_START`. Slot information uses `initial` (or `value`) and `scale`. Progress reads `value`.

On Era, entering the dead state records a synthetic `UNIT_DIED` combat log entry when unrestricted. Read it in the callback with `CombatLogGetCurrentEventInfo()`. Enable filtered events and set a matching filter for the filtered callback. Forever lacks this public reader. The fixture does not simulate a complete combat stream.

Use `group.worldPVP` to identify a world PvP group. Valid battleground AFK requests append roster GUIDs to `pvp.afkReports`. The server verdict is unknown. On Forever set `pvp.season` and `pvp.seasonSecondsLeft` to test the season countdown.

### Group finder, gamepad and loot fixtures

Use `ctx.character({ lfg = ... })` at level 9. On either client, supply a known dungeon and a proposal. Calling `AcceptProposal()` records the local response. Replace the proposal with `proposalResult = "succeeded"` or `"failed"` on the next finder snapshot to model the server result. Clearing a pending proposal without a result delivers `LFG_PROPOSAL_DONE`. On either client, set `lfg.random = { 11 }` with dungeon 11 in `lfg.dungeons`. Adding, reordering or removing IDs fires `LFG_UPDATE_RANDOM_INFO` after `GetLFGRandomDungeonInfo` reflects the new order. On Era, snapshots exercise the queue status callbacks while dungeon and raid finder access stays disabled.

For a raid finder role check, set `ctx.character({ lfg = { roleCheck = { category = LE_LFG_CATEGORY_RF, id = 11, members = {{}} } } })`. On both clients, `GetLFGMode(LE_LFG_CATEGORY_RF, 11)` returns `"rolecheck"`. A different raid finder ID does not match. Other role checks match by category. A matching proposal or active queue takes priority. This fixture supplies member counts through `GetLFGRoleUpdate()`. The legacy `GetLFGRoleUpdateMember` result remains unknown.

Both clients can read supplied scenario and flexible raid lists independently of active queues. Use known dungeon IDs in each list.

```lua
ctx.character({ lfg = {
    dungeons = {
        [7] = {}, [8] = {}, [44] = { name = "Example", typeID = 6,
            subtypeID = 4, minLevel = 10, maxLevel = 20 },
    },
    scenarioChoiceOrder = { 7 }, randomScenarios = { 44 }, bestScenarioChoice = 44,
    flexRaids = { 8 },
} })
```

`GetScenariosChoiceOrder(out)` refills an optional table. `GetNumRandomScenarios()` counts the separate random list. `GetRandomScenarioInfo(1)` returns the ID, name, type, subtype and level bounds. `GetRandomScenarioBestChoice()` reads the supplied best ID. `GetFlexRaidDungeonInfo(1)` reads the same six fields from the flex list. In this example `GetNumFlexRaidDungeons()` returns 1 and `GetBestFlexRaidChoice()` returns nil. To model an eligible choice, set `bestFlexRaidChoice = 8`. Omit a list to keep its queries unresolved. An empty list represents a known empty catalog. No panel opens or queue starts.

To inspect an Era join attempt, set `ctx.character({lfg={traceJoinRequests=true,selected={[1]={11}},dungeons={[11]={category=1}}}})`. Call `JoinLFG(1)` or `JoinSingleLFG(1,11)`. Each entry in `ctx.character().lfgJoinRequests` contains `api`, `category` and an independent list of `ids`. A batch requires a nonempty selection. A single request needs a known dungeon in the category. Reset and reload clear the trace. Neither call generates a queue or reply.

For pending selections on Era, supply `ctx.character({lfg={selected={},dungeons={[11]={category=1}}}})`. After `SetLFGDungeon(1,11)`, inspect `ctx.character().lfg.selected[1]`. Known IDs appear once in insertion order. `ClearAllLFGDungeons(1)` clears only category 1. Neither call changes preferences, joins a queue or enables a finder. Without `selected`, the calls stay unresolved.

On Era, set `lfg.catalogDetails = true` to test the same nine read-only dungeon queries as Forever. Without this flag, Era keeps reporting these calls as unresolved. The fixture does not enable matchmaking.

```lua
ctx.character({ lfg = {
    catalogDetails = true, random = { 80 }, bestChoice = 80,
    dungeons = {
        [80] = {
            pool = { 42 }, encounters = { { name = "First", texture = 11, killed = true } },
            rewards = { items = { { link = "item:9" } } },
            shortages = { { items = { { link = "item:7" } } } },
        },
        [42] = {},
    },
} })
```

`GetRandomDungeonBestChoice()` reads the supplied ID. `GetNumDungeonForRandomSlot` and `GetDungeonForRandomSlot` use that dungeon ID and preserve pool order. `GetLFGDungeonNumEncounters` returns total and completed counts. `GetLFGDungeonEncounterInfo` reads a one-based row. `GetLFGDungeonRewardLink` and `GetLFGDungeonShortageRewardLink` use the reward detail indices. With a configured `rewardCap`, the second return of `GetLFGDungeonRewardCapInfo` is the currency quantity and that of `GetLFGDungeonRewardCapBarInfo` is the dungeon ID.

To test local preferences on either client, supply `ctx.character({ lfg = { dungeons = { [11] = { groupID = -7 } }, choices = {}, collapsed = {} } })`. Call `SetLFGDungeonEnabled(11, true)` and `SetLFGHeaderCollapsed(-7, true)`. Read the maps with `GetLFDChoiceEnabledState()` and `GetLFDChoiceCollapseState()`. The latter includes header -7 and dungeon 11. Each getter can refill an output table. Era requires the corresponding map. Omitting it preserves the unresolved call report. Preference changes never join a queue.

Set `input.device` to `"gamepad"` and back to `"keyboard"` or `"mouse"` to exercise hotkey refreshes. The harness uses `input.gamepad.enabled` for cursor capability. Free look and cursor control have separate switches. On Forever, removing a temporary CVar reveals its saved value.

`GetLootInfo()` returns a separate table indexed by loot slot. Forever's `C_AutoLoot.SetUseAutoLootToggle(true)` changes the auto-loot flag for the next loot window. The fixture still controls item transfers.

### Local client feedback

At level 9, `HasKey()` checks occupied keyring slots. `SendSystemMessage(text)` delivers `CHAT_MSG_SYSTEM`. `CopyToClipboard(text, true)` strips markup and returns the byte count. Inspect `ctx.character().clipboardText` in the fake client. On both clients, `HandleAtlasMemberCommand(name)` records `ctx.character().atlasMemberRequest` until reload. It leaves the simulated clipboard unchanged. Native clipboard access and permission checks require the game.

Forever models the cursor center as the physical screen midpoint. Mouse look hides the cursor. Gamepad input shows it when cursor control is enabled.

Saving or activating a layout sends a separate layout snapshot and a false reconciliation flag with `EDIT_MODE_LAYOUTS_UPDATED`. Use `ctx.advance(0)` to drain queued callbacks.

### Spell and cursor fixtures

At level 9, set `casting.player.queuedSpellID` to a positive spell ID. During the cast, `C_Spell.IsCurrentSpell` recognizes both IDs. `SpellCancelQueuedSpell()` clears only the queued ID. Tests supply the next cast explicitly.

- Set `groundTarget = true` on a spellbook entry to follow its reticle from targeting through cancellation or placement. Placement reuses the cast GUID.
- Give a channel an explicit `castID` and `empower.stages` in seconds to exercise empower callbacks. Update its duration to delay it. Removing the channel models completion unless `interruptedBy` is set. Calling `SpellStopCasting()` models cancellation. This fixture does not establish which spells a character can learn.
- Picking up spells, macros and pet actions changes the corresponding grid. On Forever, a resolved `ReleaseAction` call appends an `actionrelease` record to `ctx.state().used`.
- When attaching a refundable bag item to mail, use `RespondMailLockSendItem(slot, accepted)` to answer the prompt. The harness checks that the held item still matches. Acceptance removes refund eligibility. Forever tracks hovered item locations separately from held items.

Era pet assist availability follows the usable pet bar and its `PET_MODE_ASSIST` entry. Cancelling tracking clears the legacy texture and spell. Forever unit rows accept `inPartyShard`, `inInteractRange`, `questTrivialRangeScaling` and `usesAmmo`.

### Spellcast outcomes

On Era, `CastingInfo()` and `ChannelInfo()` forward to the current `UnitCastingInfo("player")` and `UnitChannelInfo("player")` functions. Use the unit functions for tests that run on both clients.

At level 9, set `encounters.lifecycle` to start an encounter. Keep the same encounter ID, name, difficulty and group size in each update. Supply `success=1` for a kill or `success=0` for a wipe and include the final status list to end it. Clearing the encounter discards it without a result.

```lua
ctx.character({ encounters = {
    lifecycle = { encounterID = 42, encounterName = "Keeper", difficultyID = 2, groupSize = 5 },
    bosses = { [1] = { name = "Keeper", guid = "Creature-0-0-0-0-300-0000000001", health = 100 } },
} })
ctx.character({ encounters = { lifecycle = {
    encounterID = 42, encounterName = "Keeper", difficultyID = 2, groupSize = 5, success = 1,
    encounterUnitStatus = { { creatureID = 300, creatureName = "Keeper", remainingHealthPercent = 0 } },
} } })
```

Use slots 1 through 5 with a distinct GUID and name for each boss. In the roster callback, read `UnitGUID("boss1")` and related unit queries. A change to the GUID in any slot triggers one roster notification. The final status list describes all engaged bosses. The test supplies that history.

At level 9, change `player.absorb`, `healAbsorb`, `incomingHeal`, `dead`, `power`, `maxPower` or `powerType` to exercise the corresponding player events. Each player patch replaces the previous record. Keep unchanged fields in the patch to avoid testing a reset by accident.

To update a running cast, supply the same explicit `castID`, spell ID, unit and channel mode. Changing the duration, start time or delay updates the bar. Changing `notInterruptible` sends a separate callback. The original start time stays in effect unless you set `startTime` or `elapsed`. Anonymous casts and expired casts start again. For vehicle entry, see the [fixture fields](agent-integration.md).

At level 9 with `ct.API >= 8`, start a non-channel cast in `casting`. Finish it in a separate call. Supply a distinct `castID` when a test must distinguish repeated casts of the same spell.

```lua
ctx.character({ casting = { player = { name = "Fireball", spellID = 133, castID = "Cast-1" } } })
ctx.character({ castResult = { unit = "player", castID = "Cast-1", outcome = "succeeded" } })
```

Choose `succeeded`, `failed`, `failed_quiet` or `interrupted`. A quiet failure sends `UNIT_SPELLCAST_FAILED_QUIET`. For interruption, include the interrupter GUID in `interruptedBy`. The optional `castID` must match the stored cast. The simulator removes that unit's cast, delivers the specified outcome and then sends `UNIT_SPELLCAST_STOP`. This order is a simulator convention. Clearing `casting` without a result still sends only the stop. Elapsed time alone never implies success.

Inside a player success callback, `select("#", UnitCastingInfo("player"))` returns zero. The callback receives four arguments after the event name, including the last position when the cast bar ID is nil. On Forever, a successful `C_SpellBook.FindSpellBookSlotForSpell` lookup in the player book returns both the slot and the bank.

For binding tests, supply `ctx.character({bindings={list={{command="MOVEFORWARD", category="BINDING_HEADER_MOVEMENT", key1="W", key2="UP"}}}})`. Idle tests start with an empty list. Unknown modified click actions return one nil.

## What the fake client models

With local client source, restart the test process after you change source files. The loader caches file contents for that process and creates a fresh environment for each run. Utility functions can still depend on simulated native calls. Check visual layout, variable row heights and input timing in game.

`ct test` models Classic Era and WoW Forever from measured client censuses and Blizzard UI source. Chromium checks simulated layout, bounds and clipping with local assets, plus a reviewed center click and its callback. Native font rendering, protected or combat input and live server responses still need WoW. See [RowCheck's rendered selection](../examples/RowCheck/README.md#verify-rendered-selection) for the browser-to-game handoff. Use the table below to see what `ct test` proves offline and what still belongs in a short [in-game plan](authoring-plans.md):

| Area | Modeled in `ct test` | Test in live WoW instead |
| --- | --- | --- |
| **Client APIs & data** | Level 8 default answers: an idle character in Stormwind City (unit, group, map, screen), CVars, the Settings API, `C_AddOns`, addon messages, `C_EncodingUtil`, Blizzard's Lua helpers (`CallbackRegistryMixin`, pools, `CreateFont`, `CreateDataProvider`). Level 9 adds typed defaults for documented functions (0, false, an empty string or nil; the answered-nothing report marks each `(typed default)`), an idle character's bags and no skill lines, `WorldMapFrame` data providers and pins, curve objects, `ScrollBox` tree views, `MenuUtil`, `AnchorUtil`, `BackdropTemplateMixin` and more Blizzard helpers. Per-client globals, `C_` namespaces, `Enum.*`, `SOUNDKIT`, `RAID_CLASS_COLORS`, `WOW_PROJECT_ID`, localized enUS strings, named frames, and Blizzard Lua helpers (`CopyTable`, `strsplit`, `strtrim`, `Mixin`, `GenerateClosure`, `CreateColor`, etc.). | Real server return values (unless recorded with CTProbe) and non-enUS localized strings. |
| **TOC & Lua 5.1** | Real TOC load order, XML `<Script>`/`<Include>`, `C_AddOns.GetAddOnMetadata`/`IsAddOnLoaded`, hidden `io`/`os`/`debug`/`require`, and Lua 5.1 syntax scan. Level 8: dependencies from sibling folders, TOC load conditions and variables, XML frames, virtual templates, inline handlers, and `<Script>` bodies. Level 9: virtual fonts, XML `<Size>` and `<Anchors>` before `OnLoad`, about 1,300 more Blizzard templates, warnings for unknown templates, and case-insensitive `GetAddOnMetadata` for any TOC field. | On-screen XML layout and visual rendering. |
| **SavedVariables & reload** | Account and per-character SavedVariables, `/reload` lifecycle (`PLAYER_LEAVING_WORLD`, `ADDONS_UNLOADING`, `PLAYER_LOGOUT`, `PLAYER_ENTERING_WORLD`), character switching (`perCharacter`), and quit, crash and a file the game wrote (`savedVariablesFile`). | Writing to a real `WTF` folder, and when the game writes the `.bak` copy. |
| **Frames & events** | Real widget methods/getters (level 8: typed widget methods, one metatable per type; level 9: auto-paired widget state, scaled `GetRect`, `ctx.moveCursor` focus, census child frames, `GameTooltip:IsOwned`), Blizzard template children and mixins, `RegisterEvent`/`RegisterUnitEvent`/`RegisterAllEvents`, `HookScript("OnEvent")`, `Click()`, per-client event existence and payload arity, and common templates. | On-screen rendering, font rendering, and real mouse movement. |
| **Clock & combat** | Virtual clock (`1/32` s frames), `C_Timer` (level 9: nested timers run on the next frame), visible `OnUpdate`, `PLAYER_REGEN_DISABLED`/`ENABLED`, `InCombatLockdown()`, blocked protected frame calls in combat (`ADDON_ACTION_BLOCKED`), `SetAttribute`/`OnAttributeChanged`, `[combat]`/`[mod]` state drivers, and level 9 `SecureHandler*` snippets. | Hardware-triggered protected actions and full restricted-environment taint. |
| **Dialogs & chat** | `StaticPopup_Show` (slots 1–4, buttons, editbox, timeouts, escape, exclusive/override), `ChatFrame1` default `CHAT_MSG_` routing, known sender class colors, `showTimestamps` on sender lines, `ChatFrame_AddMessageEventFilter`, `ctx.slash`, `ctx.said`, and `ctx.sent`. | Blizzard built-in slash commands (`/s`, emotes), real chat server delivery and raid icon expansion. |
| **Tooltips & item cache** | Named scanning tooltips (`TextLeftN`/`TextRightN`, colors, `NumLines`, `ClearLines`, `OnTooltipCleared`, `GetItem`), Era `OnTooltipSetItem` vs. Forever `TooltipDataProcessor`, and async item loading (`uncachedItems`, `GET_ITEM_INFO_RECEIVED`, `ITEM_DATA_LOAD_RESULT`, `Item:CreateFromItemID` / `ContinueOnItemLoad`). | Real item tooltip lines generated by the server/client for an item ID. |

### Behavior notes

- **Functions inside measured tables:** Unmocked functions inside client tables (such as `C_GameRules.IsGameRuleActive`) return nothing unless your test mocks them.
- **Frames & events:** `IsEventRegistered` is `false` for events received only via `RegisterAllEvents`, `Click()` runs `OnClick` even on a hidden button, and a new font string's `GetText()` is `nil`. `ctx.fire` counts only frames your addon created (not `ChatFrame1`).
- **Clock & combat order:** `ctx.advance` runs due timers first, then `OnUpdate` of visible frames (`ctx.advance(1)` = 32 frames). `GetTimePreciseSec`, `debugprofilestop`, and `date` (UTC) follow the virtual clock. `ctx.combat(true)` fires `PLAYER_REGEN_DISABLED` before `InCombatLockdown()` turns `true`; `ctx.combat(false)` clears lockdown before `PLAYER_REGEN_ENABLED`. State drivers resolve on registration, every `0.2` s, and immediately after `ctx.combat` or `ctx.modifier`.
- **Dialogs:** `StaticPopup1`–`StaticPopup4` are not protected, so they open and answer in combat. `StaticPopup1Button1:Click()` runs `OnAccept`; `Button2` runs `OnCancel(..., "clicked")`. `StaticPopup_EscapePressed` checks `hideOnEscape` (and `OnEscape` on Forever).
- **Chat:** `DEFAULT_CHAT_FRAME` is `ChatFrame1`; `print` routes through `AddMessage`. `ChatFrame1` receives `CHAT_MSG_` events before addon frames and runs `ChatFrame_AddMessageEventFilter` filters (`true` hides; `false, newText, ...` rewrites).
- **Tooltips:** `ClearLines`, `SetOwner`, `SetText`, item `Set*` calls, and `Hide` fire `OnTooltipCleared` when the tooltip has lines. `SetText` and item `SetHyperlink` show the tooltip; `ClearLines` and `Hide` clear lines (`GetText()` returns `nil`). At level 9 on Forever, a private tooltip stays shown immediately after `FadeOut()` and hides after `ctx.advance(2)`. Showing it again or changing its owner cancels the pending hide. This timing model excludes the global `GameTooltip` and Era.
- **Quest response timing.** On Forever, set `ctx.character({quests={loadFrames={[1]=5}}})` before calling `C_QuestLog.RequestLoadQuestByID(1)`. This allows five virtual frame updates before `QUEST_DATA_LOAD_RESULT`. Other IDs default to zero intervening frames. The call always returns before the event. Changing the fixture affects future requests only. Use this to test pending, cancelled and out-of-order responses. Frame counts are nonnegative integers.
- **Async item loads:** For IDs listed in `uncachedItems`, `GetItemInfo` / `C_Item.GetItemInfo` return nothing and queue `GET_ITEM_INFO_RECEIVED(id, true)` (`C_Item.RequestLoadItemDataByID` queues `ITEM_DATA_LOAD_RESULT(id, true)`). Queued responses deliver in the same frame before the clock moves (on `ctx.advance(0)` or at the start of the next `ctx.advance`). `ContinueOnItemLoad` does not run synchronously on a first call; at level 10 and up, calling it again inside a callback of the same item runs at once. To test a failed load, fire `ctx.fire("ITEM_DATA_LOAD_RESULT", id, false)` (Era drops callbacks; Forever invokes them with `id, false`).
- **Measured contracts:** Exact client measurements and Blizzard source references live in [contracts.md](contracts.md).

## Good to know

- **Widget names.** At level 9, assigning a label or string to `row.name` leaves the widget's creation name intact. Use `row:GetName()` for that name. An anonymous row passes `$parent` expansion to the nearest named ancestor.
- **Tooltip checks.** A cached item can supply stock lines before your hook runs. Check the block your addon appends. With the addon disabled, check that its block disappears even when the title remains.
- **Trainer identity.** If a test distinguishes trainers by NPC, supply the NPC GUID or name. An open trainer window alone does not identify the NPC.
- **Window size.** `UIParent` normally fills the viewport. Test adaptive dimensions with a known viewport. Exercise the missing-size fallback separately by making the addon's size reader return nothing.
- **Auction refresh.** On Forever, supply listings in `ctx.state({ auctions = { open = true, rows = listings } })` before a background availability check. Saved market prices alone leave the search empty. For a refresh-only test, isolate the addon's availability check.

- **Which TOC runs.** `## Interface:` chooses the client: `10000`–`15999` is Classic Era, `16000`–`19999` is WoW Forever. Non-Classic interface numbers are skipped. A comma-separated list runs on each matching client with its own number. When two TOCs match the same client, client-specific suffixes win (`_Vanilla` or `_Classic` on Era, `_Camelot` on Forever), then any other suffix, then plain `MyAddon.toc`.
- **Addon name.** Your addon receives its name as the first value of `...` and in `ADDON_LOADED`. When a TOC is named after the folder, the folder name is used; otherwise the shared TOC prefix is used (so a repository folder like `my-addon-repo` still loads as `MyAddon`). TOC files in one folder that share no prefix are an error.
- **Process isolation.** Each test runs with the addon folder as its working directory and gets a fresh addon load. File-scope `local` variables stay visible to later tests in the same file, as in any Lua script. See [Fast test start and cache](#fast-test-start-and-cache).
- **Helper modules.** `require("helper")` loads `tests/helper.lua` (or `helper.lua` in your `--tests` folder). Prefer `require` over `dofile` when tests sit outside the addon folder. Globals read as `nil` by test or helper files never appear in your addon's nil-read report.
- **Printing debug values.** `print()` inside a test writes to the fake client's chat. To print to your terminal while debugging a test, use `io.write()`; `ct test` displays that output prefixed with `|`.
- **Time and script limits.** A test that runs longer than 300 seconds on a client stops and fails with the reason. The limit counts for one test and its load in every mode, not for the whole file. With the prepared client, a test that crashes or runs too long keeps its failure and does not run again, also when an earlier test of the file changed state, and the other tests of the file still run. For a file that runs outside the prepared client (such as one that opens files, starts processes, or uses `ffi`), or in the older mode when the test did not run in its own copy, the other tests of that file do not run and the file fails (naming the test on a timeout). If the prepared-client runner itself hangs, `ct test` stops it when no test started or ended for the time limit plus 60 seconds; the message names `CT_ZYGOTE=0`. Set `CT_TEST_TIMEOUT` to change the limit in seconds, such as `CT_TEST_TIMEOUT=900`. Event handlers, timers, `ctx.entry`, and `ctx.run` callbacks also run under a script limit of 100 million units. At level 9 and up, `ct test` counts only Lua instructions of the addon and Blizzard UI code it calls, not 20 units per call as before. A script with very many calls can pass where it stopped before, while a script that never ends still stops. Levels 7 and 8 keep the older call cost.
- **Spell tooltips at level 9.** Set `tooltip = { "Detail", { left = "Cost", right = "10", color = { 1, 1, 1 } } }` on a named spellbook entry. `GameTooltip:SetSpellByID` adds those lines after the white title. Supply the details you need to test.
- **Stock addon loading at level 9.** Check `C_AddOns.IsAddOnLoaded` before waiting for an event. An addon can already be loaded, be absent or return `WRONG_GAME_TYPE`. A successful load alone cannot verify that the panel works.
- **Dependencies at level 9.** Read each addon's saved variables in its own `ADDON_LOADED` handler. A dependent addon sees the values the dependency updated there. Data for a load-on-demand addon survives reloads while the addon stays closed. Its per-character data follows the character.
- **`ctx.reload()` rules.** Call `ctx.reload()` directly from your test function, not from inside an event handler or timer callback. If a run is open across `ctx.reload()`, your `OnRun` callback receives `"start"` as soon as it registers; with `checkThat = "early"` that can happen at file scope before saved variables load.
- **Fact limits.** Just like in WoW, `CheckThat.Report` keeps at most 30 facts per second per addon (advance time with `ctx.advance` if a test reports more) and ignores facts reported during `OnRun("end")` because the run closes first.
- **`ctx.entry` ambiguity.** `ctx.entry` returns `nil` both when an entry is missing and when it returns nothing. Check the boolean return value of `CheckThat.Entry(...)` to confirm registration succeeded.
- **Sandbox boundaries.** Your test function runs with Lua's standard libraries (`io`, `os`, `require`, etc.). Addon code invoked by `ctx.fire`, `ctx.advance`, `ctx.slash`, and `ctx.reload` runs in the restricted WoW environment without those libraries. A function you call directly from a test (such as `SlashCmdList["HELLOCT"]()`) runs with the test's libraries.
- **Trust.** `ct test` executes your addon and test Lua with your user permissions. Only run it on code you trust.
- **Stability.** `ct test`, `ct.API` (`11` adds `server`, `ctx.server`, `secrets`, `ctx.secretAnswers` and `clientState`; `10` adds `savedVariablesFile`, `ctx.quit`, `ctx.crash` and `ctx.savedText`; `9` adds optional `ctx.capture`; `8` adds explicit spellcast outcomes, `ctx.itemTextColors` and `ctx.namedTextColors`, `7`: `delayedServer`, `scenario`, `ctx.settle()`, `--confidence-min`; `6`: behavioral UI primitives `ctx.click`, `ctx.hover`, `ctx.leave`, `ctx.type`, `ctx.key`, `ctx.drag`, `ctx.scroll`, `ctx.tooltipLines`, `ctx.assertClean`; `5`: `predicts` option for `ct drift`; `4`: `failOnError` option; `3`: `ctx.character` and the `state` option; `2`: `ctx.addonSent` and the `level` option; `1` before), `ct.test`, `ct.client`, `ct.interface`, and every `ctx` field are stable: future releases only add to them.
- **Interactions.** Reports count calls to `ctx.moveCursor`, `click`, `hover`, `leave`, `type`, `key`, `drag`, `scroll`, `settle`, `slash` and `entry`, including attempts that raise. Switching hover targets counts once. Use named assertions to verify results.
- **Confidence audit.** Pass `--confidence` (and optionally `--confidence-min HIGH|PARTIAL|LOW`) to `ct test` to print and gate on a per-client behavioral confidence verdict (`UNTESTED`, `LOW`, `PARTIAL`, `HIGH`) showing scenarios, interactions, unmodeled stubs, typed and chosen defaults, mock matches and misses, guessed keys, nil reads, and handled errors. **What this result covers** gives a level for each type of claim. The threshold uses the overall level. See [What each kind of test can prove](coverage.md#what-each-kind-of-test-can-prove).
- **Durability alerts.** Set `ctx.character({ equipment = { [16] = { id = 123, pendingAlertStatus = 1 } } })`. Call `UpdateInventoryAlertStatus()` to apply all pending values once. Read the main hand with `GetInventoryAlertStatus(9)`. Use 0 for clear, 1 for warning and 2 for critical. Zero durability still forces 2. A repair clears pending warnings on repaired items.
- **Trainer opening.** Use `ctx.character({ trainer = { open = false, services = { { name = "Fire", category = "available" } } } })` on either client. Call `OpenTrainer()` to set `open` before the synchronous `TRAINER_SHOW` callback. Repeated calls leave the trainer open. Service reads use the supplied rows even before opening. `CloseTrainer()` clears the fixture.
- **Callback timing.** Use `ctx.advance(seconds)` for positive-duration animation groups. Check loop and completion order. The simulation uses the configured duration even when the first live animation finishes immediately. Spell load results follow one update on Era and precede the first update on Forever. Verify exact latency and popup geometry in game.
- **Renderable widgets.** Level 9 treats frames, textures, lines and font strings as renderable even when hidden. Fonts, animation groups, animations and ordinary Lua tables return false. `C_Widget.IsRenderableWidget(object)` uses a chosen type rule on both clients. Use `IsVisible()` to check visibility and an in-game check to confirm actual drawing.
- **Recorded requests.** When addon code calls a provider marked `request-only` for that client, level 9 lists the API in `chosenDefaults`. Examples include PvP information requests on both clients and finder joins on Era. A passing test can verify the request arguments. Client acceptance and service results remain unverified, so confidence cannot exceed PARTIAL. The confidence report omits arguments. Calls from test setup alone do not lower confidence.
- **Item buttons.** Use `CreateFrame("ItemButton", nil, UIParent)` on either client. Only Forever supplies `button.Mask`. Era also accepts `CreateFrame("Button", nil, UIParent, "ItemButtonTemplate")`. At level 9 Forever raises a missing inherited node error unless an addon supplies that template.
- **Anchored dimensions.** Use `GetWidth()`, `GetHeight()` or `GetSize()` for the resolved rectangle after `SetAllPoints`. Nested children follow the parent before any capture. Use `GetSize(true)` only when testing the explicit size set on the frame. For text that should wrap, check the final bounds with a rendered `fits` assertion at your supported UI scales.
- **Panel textures.** Level 9 includes the pinned nine-slice layouts. For a layout that formats atlas names, pass the texture kit to `NineSliceUtil.ApplyLayout(frame, layout, kit)`. A missing kit can raise an error after some regions already exist. Check the frame state as well as the error.
- **Slider layout.** Level 9 reads slider orientation from XML. An explicit orientation overrides the inherited one. A plain slider starts vertical. The three stock templates `MinimalSliderTemplate`, `UISliderTemplate` and `OptionsSliderTemplate` start horizontal. Check `slider:GetOrientation()` and the thumb layer before testing value changes.
- **Dropdown callbacks.** At level 9, hook `DropDownList1` before initializing the menu. Expect `OnShow` on the first open and `OnHide` on close. A fresh `UIDropDownMenuTemplate` has one direct button child. Level 9 excludes placeholder keys from `GetChildren()` and `GetNumChildren()`.
- **Local UI providers.** At level 9, `ctx.uiSourceInstalled("Accumulate")` returns true if the current fake client recorded Blizzard Lua as the provider for that exact name. Use a dotted name for a method. False includes missing helpers and packaged fallbacks. This checks installation only. Verify the pin before running, then assert the effect separately. A mock or addon can replace an installed helper. Keep source-dependent tests in a separate directory selected with `ct test --tests DIR`.
- **Configured source counts.** `uiSourceProviders` in the per-client confidence report counts the fewest names supplied by Blizzard Lua across configured level 9 loads, including reloads. JUnit records `uiSourceProviders.era` and `uiSourceProviders.forever` for configured clients. Zero limits confidence to PARTIAL and the warning names the affected variable. A missing field gives no source evidence. Counts include installed empty hooks. They do not prove that an addon used a helper, that the pin is correct or that every file loaded.
- **Missing frame templates.** If addon code creates a frame that needs an unknown template, level 9 lists `templates.<name>` in `chosenDefaults` and caps confidence at PARTIAL. This includes missing parents of addon XML templates when a frame uses them. A test that only creates its own fixture can still get a warning without lowering addon confidence. From level 10, `CreateFrame` with an unknown template raises the error of the game.
- **Template setup.** A test can create a tooltip for an addon to annotate. Missing template initialization helpers during that direct test call do not count against the addon. When the addon creates the tooltip, the same missing helpers lower confidence. Test addon-owned setup from the addon itself. Use the matching Blizzard UI source to exercise its stock handlers.
- **Local UI failures.** If a late-loaded Blizzard panel function throws during an addon call, level 9 keeps the zero-return fallback. The test can pass with PARTIAL confidence. The JSON report marks the call with `uiSourceError` in `emptyCalls` and lists its name in `uiSourceErrors` under confidence. It omits arguments and error text. `at` gives the Blizzard file and line. An error that your addon raises inside such a function, such as in a row initializer, goes on to the caller and fails the test. `uiSourceNotLoaded` lists each Blizzard file that did not load, per client. A successful call with no returns stays clean. Both `--strict` and `ctx.assertClean({ strictStubs = true })` reject a failed call. Check the local client source and fixture state. Recording suggestions skip these failures.
- **Blizzard's windows.** Level 10 builds the login screen from Blizzard's own files. Open a window as your addon or the player does, such as `ToggleWorldMap()`, `ToggleSpellBook("spell")` on Era, `ShowUIPanel(EditModeManagerFrame)` or a click on a chat tab. A hook on a Blizzard function also hears the calls that Blizzard's code makes. A key that nothing set on such a frame reads nil, so a call to a method that the game does not have fails. A few widget types without a recorded method list, such as `Minimap`, still accept any method. For example, on Forever only the main tooltip has `GetItem`: use `TooltipUtil.GetDisplayedItem(ShoppingTooltip1)`. [Blizzard windows](stock-windows.md) lists what is checked for each window (open `docs/stock-windows.html` locally for full filtering). To open a window that needs a parent, data or an event first, copy its steps from `tests/window_checks.lua` in the CheckThat repository. The place of a panel, the artwork and wrapped text have no proof.
- **Errors your addon raises.** At level 10 and up, an addon error that reaches the game's error handler fails the test, also from a template's `OnLoad`. Set `failOnError = false` to keep it a warning. At level 9 it is a warning unless `failOnError` is true. An error that comes back to your code or to the test, such as from a row initializer, fails the test at both levels unless something catches it. At level 8, only a template's `OnLoad` error gives a warning. Levels 5 to 7 do not run a template's `OnLoad`.
- **Pinned Blizzard UI.** After [preparing local sources](offline-and-recordings.md), run `ct test MyAddon --client era --ui-source --format json`. Use `forever` for the other client. Omit `--client` to check all supported TOCs. The command checks each selected Git revision, working tree and census build before running Lua. Invalid configuration exits with code 2. A missing provider count, zero providers or a reported source error fails the gate with code 1. Use `--tests` to isolate level 9 tests if your suite also tests earlier levels. Check `ctx.uiSourceInstalled` and assert the specific helper’s effect in source-dependent tests. A loaded helper alone cannot establish behavior in game.

- **Required helpers.** Run `ct test MyAddon --client era --ui-helper Accumulate` to require the exact Blizzard provider even when other providers load. Repeat the option for each helper. It implies `--ui-source`. Failures identify the name and load number within the test. Assert the effect through the addon to show the helper ran.
- **Measured answers.** Use `ct test MyAddon --confidence --require-current-measurements` to reject nearest matches, redacted answers, stale or unknown source builds, and inconsistent totals. This gate applies only to measured answers attributed to addon code. It permits a test with no such answers. Pair it with `--require-scenarios` for coverage and `--confidence-min HIGH` for model limitations. A current exact or derived answer can pass. A mock earns no measurement credit.
- **Measurement reports.** Confidence and scenario reports show counts per client and API. Each answer has a method (`exact`, `derived`, `nearest`) and a build status (`current`, `stale`, `unknown`). Count each answer once. The recorder follows model and Blizzard helpers back to addon code. It also recognizes named calls such as `ctx.ns.weekly()` and `ctx.ns:weekly()` when the addon returns the helper call directly. At level 9 the runner checks the function called from the test file, including local aliases, table entries, methods, `pcall` and `xpcall`. This preserves attribution when an addon callback directly returns a client query. Test setup can call that query separately without adding addon evidence. The runner leaves addon code and global functions unchanged. Calling a game function through `securecall` or `securecallfunction` from test setup stays separate from addon calls. The recorder follows addon handlers and hooks even when they return the game call directly. LuaJIT can still hide the caller in dynamic code, other helper files or deep call chains. If a measurement is missing, store the API result in a local variable before returning it and check the counts again. JUnit uses `measuredCalls.<client>.<API>.<kind>` properties. The `redacted` count indicates how many answers contained masked data. It overlaps the method and build counts. The counts omit arguments and values.
- **Empty HTML height.** Set content before measuring a `SimpleHTML` frame. Fresh frames returned inconsistent heights in game. Level 9 returns zero before text assignment and lists `widgetMethods.GetContentHeight` in `chosenDefaults` when addon code reads that fallback.
- **Sound repeats.** A same-frame `PlaySound(856, "SFX")` followed by `PlaySound(856)` while the first handle is active caps confidence at PARTIAL. The simulator returns a handle where both captures recorded no results. Avoid relying on this answer.
- **Chosen defaults.** Level 9 reports tracked assumptions such as zero joined chat channels in `chosenDefaults`. Each client lists the API names once, without arguments. A passing test that uses one earns at most PARTIAL. The test can still pass `--strict`. A HIGH threshold or `verify-addon` rejects it. Check the assumptions your addon depends on. Exercise other values with mocks, or supply measured answers. Calls made by the test itself do not count. LuaJIT can drop the caller of a tail call. For reliable attribution in helpers called directly from tests, store the API result in a local before returning it.
- **Mock answers.** `mockAnswers` counts addon calls by API and client. A rule that explicitly returns nothing counts as `matched`. A call outside every rule returns nothing and counts as `unmatched`. A miss limits confidence to PARTIAL and blocks HIGH and release verification. Ordinary assertions and `--strict` keep their behavior. Test code can still inspect total calls through `ctx.mockCalls`. A match shows the addon used a fixture. It provides no independent evidence about game behavior.
- **Report versions.** A `ct test` JSON report starts at format `1` and raises `format` as additive sections appear (for example: `4` chosen defaults, `5` mock calls, `6` configured UI counts, `7` `measuredCalls`, `8` `uiSourcePin`, `9` scenario `fidelity`, `10` `expectedAbsent`/`unverifiedAbsences`, and `11` when `--confidence` adds `confidence.<client>.types` with `logic`, `layout`, `drawing`, `events`, `server`, plus optional `windowAnswers`). Earlier keys keep their meaning. `ct verify-addon` currently writes format `20` (and added chosen defaults in format `8` and mock counts in format `9`). Counts of zero may be absent. The report omits mock arguments and return values.
- **First login.** `nilReads` includes every observed name. The confidence report lists expected initializations in `freshSavedReads`. A variable must belong to the addon's own TOC, have no seed, be read as nil exactly once during the initial login sequence after saved data is assigned, and have a value by the end of login. A global that the client does not have, that your files read as nil while they load and then create, is also expected (an embedded LibStub does this). It needs no `expectedAbsent` entry: that entry says the global stays absent, so it fails for a global your addon creates. One unexplained read in any test or reload on that client still lowers confidence. Strict census checks use the raw names.
- **Mutation testing.** Run `ct mutate <addon-folder> [--files GLOB ...] [--limit N] [--seed N] [--jobs N] [--client era|forever] [--format md|json] [--list]` to apply single-operator Lua mutations to your addon's files and measure how many your `ct test` suite kills.
- **Visual checks.** The [RowCheck example](../examples/RowCheck/README.md) verifies selection, scroll state and vertical row bounds offline and asks the player to check text clipping after a reload.
- **What unit tests do not replace.** Keep a short in-game plan ([Write a plan](authoring-plans.md)) for UI layout, protected buttons, combat interactions, and live server behavior.

## Check that a test catches a known defect

Use `ct verify-addon --faults FILE` to require a particular assertion to catch a broken version of your addon. The shared seed suite tests the toolkit. This option tests the submitted addon in separate temporary copies. Run it only on code you trust.

`ct check-plan` and `ct verify-addon` reuse a passing self-test of the toolkit. They run it again when the toolkit, LuaJIT or the UI source pins change. Set `CT_FRESH_CONTROLS=1` to run it again now.

```sh
ct verify-addon examples/HelloCT examples/HelloCT/plans/hello.yaml --expect-version 0.1.0 --offline-only --faults examples/HelloCT/tests/faults.json
```

The [starter fault file](../examples/HelloCT/tests/faults.json) checks two defects. The first makes the counter stay at one. The second reverses the reset condition. The counter test must observe 1 when it expects 2 after the second event. Replacing its assertion with `ctx.eq(2, 2, "bag updates after a second one")` leaves the original test green but reports a surviving defect.

1. Use `ct mutate ADDON --list` to find an operator and its location. Copy the full original Lua line into `source`. Leading and trailing whitespace are ignored. The line must occur once and the operator must match once on that line.
2. In a JSON object with `"format": 1`, put each fault under a unique name in `faults`. Use letters or digits first. Dots, underscores and hyphens are also allowed after the first character.
3. Give each fault a relative addon Lua `file`, `source`, `operator`, required `scenario`, required `check` label and exact `diagnostic` after the file and line number. Use forward slashes. The selector rejects links, paths outside the addon, tests, libraries and executable replacements. Optionally set `clients` to `["era"]` or `["forever"]`. Both run by default.
4. Pass the file to every verification that depends on it. Use the same option with `--ui-source` or with live evidence. Missing or stale instructions stop the command. A survivor, a different failure, or an unsupported simulator answer prevents a pass on the affected client.

In report format 18, read `clients.<client>.workflow.authorFaults` for each fault's result. `detected` requires the clean scenario and the expected failure at the named check. Review `scenariosWithoutAuthorFaults` for required scenarios with no fault selected. When the option is omitted both fields are absent. Older reports also lack these fields. Neither an empty list nor a perfect score establishes coverage of defects you did not select.

## Verify both clients

`ct verify-addon` runs tests at default offline level 11 (loading Blizzard's UI code from `ct setup --ui-source` unless tests explicitly declare `level = 9`), and ignores `CT_TEST_LEVEL` and ambient `CT_UI_SOURCE_*` variables unless you pass `--ui-source`. Use trusted addon folders. This command runs Lua tests with local file access.

```sh
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --out build/row-offline.json
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --dest evidence --probe <era-CTProbe.lua> --probe <forever-CTProbe.lua> --out build/row-verification.json
```

If your plan needs a dependency or custom setup, pass the same `--hooks plans/myaddon.hooks.lua` file you use with `ct replay-flow`. Hooks run local Lua. Supply only files you trust. The verifier uses that file in both full and focused replays. It checks the final attempt of every selected step on each applicable client. Each must pass, and an automatic step must settle automatically. Use ordinary `ct replay-flow` to explore deliberate partial or skipped outcomes.

For a second comparison with Blizzard UI Lua, run `make ui-source` in the checkout or prepare both clients with [the toolkit](offline-and-recordings.md). Set both printed source paths when using the toolkit. From the checkout run

```sh
CT_ENV=build/ui-source.env ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --ui-source --out build/row-pinned.json
```

This mode checks both local Git revisions and client builds before running addon code. Missing, dirty or incomplete source checkouts fail without a download. Each required scenario, plan offline block, seeded control and isolated fault needs level 9 providers. A source failure can affect only one client, so inspect both results. Plan flow replay still checks the runner in the plain harness. Assert the exact helper with `ctx.uiSourceInstalled` when an addon depends on it.

Before simulation, `ct verify-addon` checks numeric version comparisons on the first step against the target. It also applies the plan quality checks for plans with `purpose`. A player override cannot prove that an automatic step worked. Strict comparisons require `by: auto` on those results.

Replay can generate the facts it expects. Test the actual callbacks separately. The RowCheck regression loads the compiled plan, clicks the addon button, reloads both addons and checks the result without injecting passing facts. It exercises wrong versions, stale readings, missing measurements and clipping verdicts.

Each card in a `ct verify-addon` plan needs at least one required assertion. A player can judge whether a label is clipped while a required fact confirms which row is visible. Diagnostic checks alone cannot confirm a pass. The verifier lists all affected card IDs before replay. Ordinary plans can still use player-only checks.

Both TOCs must name the same addon and version. Supply required scenarios for both clients in `tests/scenarios.json` or with `--scenarios FILE`. Link each applicable plan step with `predicts` on a required scenario. A missing assertion, a failing test, an unlinked step, an unknown step or a confidence level below HIGH fails the offline check. The command also replays the plan, runs any offline block from the parent of the addon folder and checks 36 independent seeded faults on each simulator. These include missing a change in maximum mana, missing a buff on the second page, stopping a bag scan at an empty slot, an earlier item request overwriting a newer choice, a protected button applying the first deferred unit after combat, a recycled row acting on the previous item, a late icon update overwriting the current item, duplicate background reports for one event burst, a stale timer clearing a replacement run’s pending report, a disabled setting reverting on reload, an annotation replacing a cached tooltip title, a dropdown close callback firing on open, an incorrect scroll offset after reload, incorrect pointer focus under an overlay, a pending request after an item lookup fails, missing reports while a panel is hidden, a late report reaching a replacement run and a missing report after reload. The default uses up to eight available CPUs. Use `--jobs N` to limit concurrency across faults and clients. Each fault runs in an isolated copy. The comparison fails if either copy uses an unsupported answer or an approximate, redacted or outdated measurement. These faults test the harness. Use `ct mutate` for the addon's own code.

When a plan includes an offline block, set `offline.tocs.era` and `offline.tocs.forever` to the files selected by `ct test` for that addon. Both paths can name a shared TOC that lists both interfaces. The verifier checks both paths before replay. It passes the selected client interface and addon name to the runner even when the checkout folder has another name. Verification loads CheckThat’s own API before the addon, as a default `ct test` run does. For level 9 blocks it also rejects blocked actions, retained table violations and errors from secure callbacks, including errors a custom handler consumed before reload. The block report gives counts and confidence without the error text. Standalone `ct offline` retains its older API for existing plans.

Report format 7 adds the interface, build, confidence and measured calls to each `offlineBlock`. A passing block needs HIGH confidence and the expected simulator build for verification. Older levels without a build still run with `ct offline`. Use level 11 for new blocks, or level 9 without Blizzard's UI code. Each client's top-level `measuredCalls` combines the block and scenario counts.

In the JSON report, `measuredCalls` counts returns supplied by measured-value templates during addon execution. `exact` matches the recorded argument key, `derived` uses measured data in a calculation and `nearest` reuses a different key or an ambiguous one. CTProbe records `player,1` for two arguments, a unit token and a number. Passing one string `"player,1"` or passing `"1"` instead of the number can return the same answer but counts as `nearest`. Empty string arguments, normalized GUIDs and extra arguments ignored by measured formatters, daily reset or minimap reads also lack an exact match. The optional `redacted` count marks answers containing a privacy placeholder, including a nested field or anonymized player GUID. Each affected call counts once, even with several placeholders. It still has its own argument match and build status. Nearest and redacted answers block offline verification. Since report format 2, the verifier also counts the same calls by source build. `current` matches the simulator census, `stale` differs and `unknown` lacks a source build. Read these counts separately from the argument matches. Any stale or unknown answer used by the addon sets `attributedCalls` to false and blocks live verification. Unused templates do not affect that flag. Other models and uncalled APIs are outside these counts. See `confidence` for stubs, defaults, nil reads and guessed keys. The command omits arguments, return values, player notes and run IDs.

A run is complete when every selected, applicable card has a Pass, Partial, Fail or Skip result. Verification treats a complete run like an explicitly ended run. Only valid passes with matching evidence for the same plan, addon version and client build earn credit. A pending or reopened card keeps an unended run open.

For the full check, [collect the finished runs](harvesting.md) and supply the two saved probe files after `/ctp behavior` and `/reload`. Review `builds` for differences between census, gap and value readings. A `missing` value means the bundle lacks a usable measurement or a required calibration input. Value bundles need at least one usable template recorded on the declared build. Older templates may coexist. The verifier checks the build of each template the addon uses. An `ambiguous` gap bundle contains multiple observations for a check that expects one. A `mixed` bundle includes readings from another build. These states block live verification and preserve the offline result. In report format 10, a complete `probe` comparison lists build or interface mismatches under `provenanceDifferences` and changed widget fields under `differences`. Empty field differences on incompatible builds cannot establish agreement. An incomplete reading has no field comparison. A build difference, missing or incompatible probe, unreadable revision or unresolved step blocks verification. Use a dedicated evidence folder for the release. Format 11 adds `conflictingRevisions` for collisions logged during collection or import. Resolve conflicts and unreadable revisions with [evidence health checks](harvesting.md) before preparing more player checks. All matching current results must agree. Retry a failed attempt in its run. The `unresolved` list names steps still needing evidence and `categories` gives their setup groups in plan order.

The probe saves widget checks across reloads and measures timers again on load. Verification checks both builds independently. It requires one counter tick between scheduling and running `C_Timer.After(0)` inside a timer or an `OnUpdate` handler. Look for `timers.build`, `timers.afterInAfter` and `timers.afterInOnUpdate` in the probe diagnostics. Older files without timers still support widget comparisons with `ct behavior`. They cannot verify a release.

When `builds.gaps` is `mixed`, required evidence still depends on another build. A group with archived Forever 71309 readings can qualify for 71346 if its 71346 readings independently satisfy every required scene and pass replay. The offline toolkit can still check historical behavior and must report `alignedBuilds: false`. Live verification stays blocked. Forever 71427 now supplies current item fields and a recorded Rogue talent tree. Historical item fields and trees stay excluded from current static providers. A static replay checks that the simulator returns the recorded fields. It does not independently establish their accuracy. Repeating the widget plan cannot refresh these measurements.

`ct verify-addon` lists failed calibration groups on standard error. It separates groups with historical data only from groups with incomplete current observations. For example, `calibration era H3: mismatch` means a dependency reload reading disagrees with the replay contract. H3 and H5 check saved counters, callback order and return counts separately for each session. W6 checks the captured reputation viewport, including the initial scroll range. It does not establish how the screen looks or how far a wheel action moves.

W19 and W23 check idle protection and fresh widget results across 14 types. At level 9, use `select("#", frame:GetLeft())` to check return count before anchoring. A call such as `tostring((frame:GetLeft()))` uses parentheses to pass a single value when the getter returns no values.

For failed item loads (I4), verification checks each lookup form, the request return count, and both failure callbacks. Incomplete readings give `missing`. A different callback order, success flag, or interval gives `mismatch`. Review the saved trace before collecting another sample.

### Prepare the remaining player checks

Add `--handoff build/review` to either verification command. After the offline checks pass, the tool writes `build/review/plan.ct` and `build/review/guide.txt`. The full verification command can still exit 1 when live evidence is incomplete. Inspect the report before sending a guide. Use a new output folder for each handoff.

If typed or chosen defaults are the only offline blockers, replace `--handoff build/review` with `--diagnostic-handoff build/diagnostic`. Each default must appear in a required scenario that passed its checks and predicted a card. The guide names the assumptions for each affected client. It uses the same plan, prerequisites and focused replay as a normal handoff. New runs target only unresolved cards linked to those scenarios and their required categories. Continue an existing open run first if the linked checks still need evidence. When all linked cards have matching results, unrelated open cards need no action for this investigation.

A successful diagnostic export exits 1. The report keeps `offlinePassed` and `verified` false. Use the guide to check what the player sees. A visual pass cannot establish a native event payload or API return. Resolve the underlying assumption before claiming verification. If no eligible diagnostic guide can be made, the command reports an error. Use the ordinary handoff when offline checks pass.

The guide groups cards by client. Each card names the step, its role and the required offline scenarios that verified their checks and predicted that step on this client. Read the prerequisites, action and expected result under the card title. Each Card command line shows one command from the card. If Run already executed a command, skip its copy box. Follow reload and screenshot prompts when the card shows them. After the result, follow any cleanup, log save or export instructions.

The automatic checks line lists labeled required assertions. It omits optional diagnostics and raw logs. These labels describe what the game will check. They do not indicate a pass. A resumed run shows only unfinished cards and skips the initial setup instructions.

Read `clients.<client>.workflow` alongside the client build and `required` count in the development report. `executed` counts required scenarios with one unambiguous result. `checked` counts those that passed the named assertions and event sequence. `blocked` lists the other required scenarios. `conditional` lists checked scenarios that depend on unsupported answers, including matched mocks. These can demonstrate addon logic. The verifier withholds an offline pass for a conditional scenario or a mocked answer in the plan’s offline block. An unrelated matched mock in another test does not disqualify a required scenario.

`matchedSteps` counts plan steps with matching evidence and no conflicting result. `corroboratedSteps` counts them only when the full client verification passes, including current build and probe checks. Neither count certifies the behavior of every API used by a step. The bundled RowCheck example also reports `controls` for deliberate faults in that workflow. Other addons must test their own failure cases separately. The shared seeded checks test the harness.

Format 17 adds optional `clients.<client>.scenarios[].fidelity` with the same details as `ct test --require-scenarios`. The RowCheck candidate gate checks scenario measurements against the client totals and rejects conflicting simulator limitations.

Format 16 adds `clients.<client>.probe.sessionBuild` when a newer timer session shares the retained widget check's interface. The guide uses that session for completed checks, conflicts and retries. The widget reading keeps its original `probe.build`. These different builds block live verification. Older reports and matching sessions use `probe.build` for guidance.

Format 15 adds `clients.<client>.probeConflicts` when the probe and simulator builds differ. It lists each disputed step and its distinct statuses on the probe build, even when a simulator-build run passed. An empty map means no disputes were found on the probe build. Reports through format 14 omit the field. Only `evidence` evaluates the simulator build for release credit.

If `evidence` or `probeConflicts` lists `selection-conflict` or `open-selection-conflict`, compare the latest export with the compiled plan. A recorded result must belong to the expected category and agree with the saved selection and step list when present. When the export includes a step list, its known steps must keep their relative plan order. Background attempts can finish in any order. The guide asks for export review before requesting more player actions.

If a finished pass conflicts with another finished result on the same build, review the saved runs before requesting another test. Another pass cannot clear an earlier conflict. The guide identifies the disagreement before any continuation instructions. It holds pending cards and new focus commands for that category and any category that needs a captured value from it. Keep open progress. Independent categories and the other client remain available. The report keeps the unresolved steps until verification succeeds.

A player decision covers what remains after the automatic readings. Background steps can finish while the player works on another card. Report format 3 lists conflicting open attempts in `openConflicts`. Review those steps in the original run before ending it. If a different run passed the same card, use **Past runs** to find the original character. Expand the category in `/ct tracker` and check which run shows the card as skipped. Repeating the passing run leaves the skip unresolved. The guide holds import instructions for that client until the conflict is resolved. Format 11 also lists unfinished selected cards in `pendingSteps`. Continue these in the original run. The guide lists the cards in plan order and withholds new import commands. If two characters have complementary results, finish the run with the listed cards still pending. The guide prefers the shortest list that can finish the outstanding checks on one build. If `pendingEnd` lists cards but the save lacks enough information to resume, check the tracker and collect again. Closing the run cannot supply missing results. Run verification again with the latest save before asking the player to repeat anything.

If `unreadableRevisions` is positive, run `ct status` on the same evidence folder. A renamed revision or a run copied into another run’s folder can block verification. For each passing card, the final attempt must agree with the card result and any recorded claim and evidence markers. An earlier pass cannot supply proof during an unfinished retry. A completed retry can replace an earlier failure. For strict drift checks, addon verification and failed fact replay, every attempt in the step must have a verdict. Each recorded attempt number must match its position, starting at 1. Older records can omit the number. Recorded times must follow the order of attempts on each card and stay within the run. Equal times are valid. Background cards can finish in any order.

Format 14 includes `clients.<client>.measurementInventory` for the bundled return values. Each template represents one saved argument combination. Compare `current`, `stale`, `unknown` and `invalid` with `templates`. Compare `allCurrent`, `someCurrent` and `noneCurrent` with `apis` to see how many API names have all, some or no templates from the census build. Empty template maps do not count. A current recording for every saved combination still leaves unrecorded inputs and client states untested.

`alignedBuilds` checks the declared sources and requires a usable current value. A bundle can also include older templates. Check `measuredCalls` for the answers the addon actually used. Unused older recordings do not block a run.

Format 14 adds `clients.<client>.uiSourcePin` only in source mode. Compare the Git commit with the configured pin, check `confidence.uiSourceProviders` and `seeds.confidence.uiSourceProviders` for positive minimum counts, and require `seeds.source` equal to `enabled`. Older reports cannot establish a pinned run.

Format 13 adds `observations` for unresolved steps on each client. An empty list means no matching addon and plan title supplied a record for that step. Each observation shows the plan category, selection when known, saved verdict, retry flag, revision, build and whether the run ended. Check `samePlan` and `sameVersion` before comparing an observation to the current request. These details explain the status without granting verification. They omit names, run IDs, notes and logs.

For a reopened card, use `/ct tracker` on the original character. If all selected cards have results, collect the latest save without repeating the checks.

Format 20 adds `completeAttemptWriters` per client. It lists the CheckThat versions for which one finished run matched every required step, with each matched attempt opened and finished by that version. `unknown` means an attempt lacks a version, and `mixed` means that known versions differ. `completeRunWriters` keeps its meaning: it names the version that last saved the run. Add `--require-attempt-writer VERSION` to fail unless each client lists that version. Add `--require-error-coverage` to fail when a matched attempt has a `formatRev` below 10 or an `errorCoverage` value, which means that CheckThat could not confirm that it received Lua errors. Both flags need live evidence, so they do not work with `--offline-only`. A failed requirement appears in `requirementFailures`.

Format 12 adds `completeRunWriters` per client. Each listed CheckThat version wrote a finished run that matched every required step. Missing or invalid versions appear as `unknown`. Older reports omit this field. An empty list can accompany a verified addon when different runs cover different steps. The RowCheck release pilot requires the entire selection and reload sequence in one run per client.

Report format 5 adds `pendingCalibration`. When the probe or its saved session is newer than the simulator, the guide sets aside finished matches from that newer build. Update the simulator and rerun verification with the saved evidence. These steps stay unresolved for release until the builds agree. Conflicting results still need review. If the saved probe predates the simulator, look for a newer save first. Older runs remain visible for review and cannot suppress current checks or direct you to resume or close a stale run.

The guide omits pending cards already covered by matching finished evidence. A conflicting category or step order on a current pending card requires export review, even when a different run passed. A newer probe does not cancel a matching open result from the simulator build. Collect that result before deciding whether a new check is needed.

To find the original character, use `/ct settings home` and check **Past runs**. For a matching open run, return to its character, select **Open run** if needed, and use `/ct status run` to confirm the active addon. Open `/ct tracker` to continue unfinished checks. After the last result, type `/reload`, then collect. Use `/ct end` only to close the run in game. Only clients with outstanding checks receive import instructions. For those clients, import the original plan and paste the client’s `/ct focus` command. The tool replays that exact selection before writing the guide. It retains whole categories and earlier categories that supply captured values. Keep any unrecorded prerequisites in the same category as their dependent step. If the command would exceed 255 characters, the guide lists the categories to pick manually. Confirm the plan, client and version yourself when picking manually.

Exit 0 means that the requested checks passed. With `--offline-only`, only `offlinePassed` can be true. A full release check needs `verified` on both clients. Exit 1 means at least one check failed. Exit 2 indicates an input or setup problem. `--jobs N` sets test workers (default: available CPUs up to 8).
