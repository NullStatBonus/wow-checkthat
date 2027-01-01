# CheckThat — Set up visual testing

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

CheckThat 1.9.0 can catch a clipped label even when the Lua test says the right text is present (in-game version 2 plans require CheckThat 1.6.0 or newer). Start with a preview. Then run a browser check that can fail your build. The examples run on Classic Era and Forever without WoW. LootCheck shows a saved drop and a scroll regression. RowCheck is the minimal selection regression example.

**Does your addon attach to a Blizzard window?** See [Blizzard windows](stock-windows.md) for the reviewed hosts, tabs, and triggers (or open `docs/stock-windows.html` locally in a browser for full filtering across all frames), then [try the stock window example](#test-against-a-blizzard-window).

## Preview a test without installing Playwright

Install the [toolkit and Python dependencies](setup.md). Start in the folder containing `tools`, `examples` and `evals`. That is `ct-test-plan/ct` in the toolkit ZIP or installed skills, `skills/plan/ct` in the Claude plugin, or the root of a source checkout.

Use one of these blocks to put this toolkit first on PATH and copy all three examples into a fresh working folder. Keep that terminal open. The last line prints the folder where your reports will go. Leave the installed files unchanged.

**macOS or Linux** — If your ZIP extractor dropped the launcher's execute permission, run `chmod +x tools/ct` on an unpacked copy first.

```sh
CT="$PWD"
export PATH="$CT/tools:$PATH"
WORK="$(mktemp -d "$HOME/ct-visual.XXXXXXXX")" && cd "$WORK" &&
mkdir examples &&
cp -R "$CT/examples/RowCheck" examples/ &&
cp -R "$CT/examples/LootCheck" examples/ &&
cp -R "$CT/evals/ct-test-plan/fixtures/SampleAddon" . &&
chmod -R u+rwX examples/RowCheck examples/LootCheck SampleAddon &&
pwd
```

**Windows PowerShell**

```powershell
$CT = $PWD.Path
$env:Path = "$CT\tools;$env:Path"
$work = New-Item -ItemType Directory -Path (Join-Path $HOME ("ct-visual." + [guid]::NewGuid()))
Set-Location -LiteralPath $work.FullName
New-Item -ItemType Directory examples
Copy-Item "$CT\examples\RowCheck" examples -Recurse
Copy-Item "$CT\examples\LootCheck" examples -Recurse
Copy-Item "$CT\evals\ct-test-plan\fixtures\SampleAddon" . -Recurse
Get-ChildItem examples\RowCheck, examples\LootCheck, SampleAddon -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
Get-Location
```

Run `ct doctor --tools`. The first line should name CheckThat 1.9.0 or newer (version 2 rendered plans work from 1.6.0; default level 11 and `ct setup --ui-source` require 1.9.0+) and the toolkit you selected. [Resolve missing tools](setup.md#4-verify-your-installation) before continuing.

```sh
ct test examples/RowCheck --render build/first-look --name "last row survives reload"
```

Open `build/first-look/index.html` locally. Choose **Classic Era** or **Forever**. Compare `row.select` with `row.restore`. Row 12 should stay selected after reload. This timeline lets you inspect the layout. The next example checks a label automatically.

### Track a loot drop

LootCheck uses included uncompressed 32-bit TGA artwork in both the native addon and the browser. Uncompressed 32-bit TGA uses CheckThat's built-in decoder, so the preview needs neither Pillow nor local game art (RLE/24-bit TGA and BLP files require Pillow).

```sh
ct test examples/LootCheck --name "tracked drop survives reload" --render build/loot-first-look
ct test examples/LootCheck --name "replay the scroll bug" --render build/loot-bug
```

Open `build/loot-first-look/index.html` and compare `loot.track` with `loot.visible`. Then open `build/loot-bug/index.html` and compare `bug.saved-but-hidden` with `bug.recovered`. In the deliberate scroll regression, the saved ID is still 8112, but Emberglass Blade is outside the visible part of the list. A second reload restores the scroll position.

## Set up automated browser checks

- **Players** need only the CheckThat addon. Use CheckThat 1.6.0 or newer to import a version 2 plan. Existing version 1 plans still work.
- **Automated visual checks** need a matching [CheckThat toolkit](setup.md), Python 3, PyYAML, jsonschema, LuaJIT, Node.js 22, npm, Playwright and Chromium. CheckThat calls Playwright directly. Ordinary Lua tests need no browser.
- **Agent browser access** uses [Playwright MCP](https://github.com/microsoft/playwright-mcp). Install it to let an agent inspect a local preview, take a snapshot or try a click. Install the Playwright library for automated checks even if MCP is already connected.
- **Local fidelity** needs matching game assets. Use [local assets](#private-artwork) for a real addon. `--visual-profile synthetic` strips `Fonts\FRIZQT__.TTF` so the bundled examples run without game files (other WoW fonts or custom fonts still require local assets). Its fallback font is suitable for testing the harness only.

### Install the browser once

Install the Playwright library and its matching Chromium build. These commands use a dedicated folder. On Linux (especially clean CI runners), pass `--with-deps` to `install` (`node "$CT_BROWSER/node_modules/playwright/cli.js" install --with-deps chromium`) so Chromium's system libraries are installed too.

**macOS or Linux**

```sh
CT_BROWSER="$HOME/.local/share/checkthat/browser"
npm install --prefix "$CT_BROWSER" --save-exact playwright@1.66.1
node "$CT_BROWSER/node_modules/playwright/cli.js" install chromium
export NODE_PATH="$CT_BROWSER/node_modules${NODE_PATH:+:$NODE_PATH}"
```

For future terminals, add this line once to `~/.zshrc` for zsh or `~/.bashrc` for Bash.

```sh
export NODE_PATH="$HOME/.local/share/checkthat/browser/node_modules${NODE_PATH:+:$NODE_PATH}"
```

**Windows PowerShell**

```powershell
$CT_BROWSER = "$env:LOCALAPPDATA\CheckThat\browser"
npm.cmd install --prefix "$CT_BROWSER" --save-exact playwright@1.66.1
node "$CT_BROWSER\node_modules\playwright\cli.js" install chromium
$env:NODE_PATH = (@("$CT_BROWSER\node_modules", $env:NODE_PATH) | Where-Object { $_ }) -join ';'
```

For future terminals, save the directory once in your user environment. This preserves existing user entries.

```powershell
$modules = "$CT_BROWSER\node_modules"
$prior = [Environment]::GetEnvironmentVariable('NODE_PATH', 'User')
if ($modules -notin ($prior -split ';')) {
    $paths = (@($modules, $prior) | Where-Object { $_ }) -join ';'
    [Environment]::SetEnvironmentVariable('NODE_PATH', $paths, 'User')
}
```

CI jobs and desktop agents may start outside your shell. Set `NODE_PATH` to the same modules directory in the environment that runs `ct`.

### Check the browser

```sh
node -p "require('playwright/package.json').version"
node -e "require('playwright').chromium.launch().then(async b => {console.log(b.version()); await b.close()})"
```

Expect a Playwright version and a Chromium version. The last command confirms that Chromium launches.

## Run your first rendered plan

Use the copy of [SampleAddon](../evals/ct-test-plan/fixtures/SampleAddon/tests/test_foundation.lua) in your working folder. Its [display card](../evals/ct-test-plan/fixtures/SampleAddon/plans/rendered.yaml) requires “Sample alert” to fit, paint visibly and sit within one pixel of center.

`SampleAddon` runs at default offline level 11, which needs Blizzard's UI code once (`ct setup --ui-source`; [Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or set `CT_TEST_LEVEL=9` (`$env:CT_TEST_LEVEL = "9"` in PowerShell) to run without it.

```sh
ct check-plan SampleAddon SampleAddon/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/alert --out build/alert.json
```

Look for `Browser (synthetic)  2/2 rendered cards passed`. One card ran on each client. The command prints `Ready for player review` because a player still needs to check the native UI.

Open `build/alert.json`. Under `plans[0].visual.cases`, find the `display` card for each client. Inspect the text, fit, paint and centering results. CI can read `build/alert.junit.xml`.

### Make the browser catch a clipped label

In your copy of `SampleAddon/Core.lua`, change `label:SetSize(180, 24)` to `label:SetSize(4, 24)`. Save and run the check again.

```sh
ct check-plan SampleAddon SampleAddon/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/alert-fail --out build/alert-fail.json
```

Expect exit code 1. Lua can still read the full string. Look for `display: browser fail: Displayed text is clipped` on both clients. The browser stops at that card, so later checks can also appear unfinished. Inspect `label` and `fit` in `build/alert-fail.json` first.

Restore `label:SetSize(180, 24)`, save and rerun.

```sh
ct check-plan SampleAddon SampleAddon/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/alert-fix --out build/alert-fix.json
```

Expect exit code 0 and two passing cards. Compare the reports. To try a click, [verify the RowCheck selection](../examples/RowCheck/README.md#verify-rendered-selection) in this same folder.

### Check a tracked drop

Use your copy of [LootCheck](../examples/LootCheck/README.md) to test the same selection and reload with three checks.

```sh
ct check-plan examples/LootCheck examples/LootCheck/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/loot-rendered --out build/loot-rendered.json
ct compile examples/LootCheck/plans/rendered.yaml -o build/lootcheck.ct
```

Lua checks the saved item ID and scroll position. On each client, a real browser click on Emberglass Blade invokes its Lua callback once. After reload the browser checks the tracked name for text, fit and visible paint. Expect four passing rendered cards in `build/loot-rendered.json`.

The final check is in game. [Import the compiled plan](../examples/LootCheck/README.md#check-in-game) and select Emberglass Blade. After reload, without scrolling, confirm the full name and gold bookmark are visible at the bottom of the list. The native font and layout need a player's review.

For your own addon, [bind a card to a Lua frame](#verify-rendered-plan-cards), [declare the expected result](authoring-plans.md#declare-rendered-checks) and [verify the handoff](verification.md#verify-the-rendered-handoff). Use the default local profile and your private assets for real layout decisions.

## Optional browser review

Use a toolkit with `ct.API` 9 or newer for these options. Ordinary `ct test` runs need no visual assets, server, Node, or browser. From a [working copy](#preview-a-test-without-installing-playwright), save `index.html` and `scenes.json` under a private output directory. Choose a dedicated directory for each recording you want to keep; a repeat run replaces the previous timeline.

```sh
ct test examples/RowCheck --render build/row-view --capture-interval 250
```

Open `index.html` locally, choose a client and test, play the timeline or select a step, and click a widget to inspect identity, bounds, clipping, opacity, and input state. **Save PNG** exports the scene. The warning list flags unresolved anchors (a widget or its anchor target has no point), approximate text measurements, missing art, unreadable font files, or atlases without usable coordinates. A label without an explicit size takes its estimated text size so anchored labels stay clear.

The preview draws gradients from `SetGradient`, and text shadows from `SetShadowColor`/`SetShadowOffset` or from a custom font object. An `EditBox` gets generic input-box chrome only when a template with `Input` or `SearchBox` in its name supplies one. The 20 most common game fonts (`GameFontNormal`, `GameTooltipText`, `QuestTitleFont`, etc.) use their measured shadow (or none); other game fonts keep a generic shadow. On Classic Era, a font string with only `SetFont` and no font object shows no shadow at all, as in the game. In a repository checkout, run `examples/PaintCheck` to inspect each case.

A `BackdropTemplate` frame shows its background and border, with `insets`, `edgeSize` and tiling. `SetVertexColor`, `SetBackdropColor`, and `SetBackdropBorderColor` multiply the image, and the preview assumes that the game does the same. `Interface\Buttons\WHITE8X8` needs no game files. Other game textures still need [private artwork](#private-artwork). A texture with a color but no file, atlas, or `SetColorTexture` draws nothing. The viewer warns about `Skewed texture coordinates` when the eight values of `SetTexCoord` form no parallelogram. Coordinates outside 0 to 1 always repeat the image, also with `tileEdge = false`, where the game can stretch its last pixels.

Level 9 capture records assertions, test exit, and hook failures; `--capture-interval MS` samples after virtual frames at that interval. Consecutive identical frames share one scene, and reloads start a new widget identity range. To check overlapping windows, capture before and after `Raise()` or `Lower()` (peers at equal strata and frame level follow parent/child mouse-focus order). Use `painted` for visible contribution and `receivesPointer` for hit testing—a transparent frame can intercept clicks.

```lua
local driven = ctx.capture and ctx.capture("row.select")
if not driven then ctx.click(ctx.ns.selectLast) end
ctx.eq(RowCheckDB.selected, 12, "last row selected")
```

### Private artwork

Use `--art DIR` for a local extracted tree containing `Interface` and `Fonts`, or files named by numeric file ID (also checks client/build subfolders such as `era/1.15.9.71313/` and an optional `listfile.csv` with `123;Interface/Icons/example.blp` rows). The tested addon's own referenced media loads from its folder.

Use `--wow DIR` for a local WoW installation with `.build.info`, `Data`, and the matching build (requires the ANSI build of CascLib 3; set `CT_CASCLIB` to the absolute library path if needed). PNG, uncompressed 32-bit TGA, and supported fonts work directly; BLP and RLE-compressed or 24-bit TGA require Pillow in the Python environment used by `ct`. No assets are downloaded. The private cache lives at `$XDG_CACHE_HOME/checkthat/visual` or `~/.cache/checkthat/visual`. Keep captures, images, and baselines local.

With an explicit `ctx.character` screen size and the matching Friz font file on Forever or [Era 71313](contracts.md#era-panel-calibration), the viewer [estimates font size and line height](contracts.md#forever-panel-calibration) on the physical pixel grid (affected widgets appear in `estimatedFontIds`). On Forever (builds 71542 / 71619) and Era 71313, the simulator also estimates plain Friz widths at sizes 10 and 12 from saved samples without local font files when screen height is set.

### Compare approved screenshots

With Playwright and Chromium installed and available on `NODE_PATH` (matching Playwright version, browser version, platform, scale, and local art across runs):

```sh
ct visual approve build/row-view --name "last row survives reload"
ct visual test build/row-view --name "last row survives reload"
```

Inspect scenes before approving. The default baseline catalog is `<capture>.baselines` (override with `--baselines DIR`). Approval replaces the selected catalog atomically; test mode leaves references unchanged and checks control state, bounds, clipping, overlap, and pixel differences (`visual-results/results.json`, `junit.xml`, actual/expected/diff PNGs). Changed/missing baselines or layout errors fail; warnings alone give an incomplete verdict and exit `3`. Failed or incomplete runs cannot be approved. (`ct visual` is a maintainer/preview command; use `ct check-plan --visual` for the stable author handoff gate.)

### Drive a paused test

Select one test and client, start a live session, and open the private loopback URL printed in the terminal:

```sh
ct test examples/RowCheck --client era --name "last row survives reload" \
  --render build/interactive --live --pause-at row.select
```

Click, scroll, hover, drag, type, advance virtual time, inspect widgets, and click **Resume test** to return control to Lua. `ctx.capture(...)` returns `true` after a successful click, key, edit, drag, or scroll, and `false` for static capture or observation-only pauses (`ctx.capture` is `nil` outside visual runs). Always assert the resulting Lua state. If an input handler throws, CheckThat aborts the session and leaves earlier recordings untouched. A new `input.json` requires a unique test match; sessions expire after 30 minutes.

Playwright scripts can drive the same URL by role or `#scene` `data-name` / `data-id`, awaiting `page.evaluate(() => window.ctView.idle())` after input and clicking `#resume`. Replay a saved `input.json` against the exact same test, client, build, checkpoint, and scene:

```sh
ct test examples/RowCheck --client era --name "last row survives reload" \
  --pause-at row.select --replay-input build/interactive/input.json \
  --render build/replayed
```

### Test against a Blizzard window

Prepare the [pinned Blizzard UI sources](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) (`ct setup --ui-source`). Check [Blizzard windows](stock-windows.md) (or open `docs/stock-windows.html` locally for full filtering) to see supported hosts on each client, and [What level 9 cannot test](level-9-gaps.md) for what changes without UI source.

Save this as `MyAddon/tests/test_auction.lua`:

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

These level 9 fixtures exercise stock hosts on both Era and Forever pins:

| Window | Fixture prerequisites and opening path | Interaction |
|---|---|---|
| Auction | `ctx.state({auctions={open=true,rows={}}})`. Enable the service and use an eligible account. | `AuctionFrame` on Era, `AuctionHouseFrame` on Forever. Stock tabs and close/reopen. |
| Trainer | Set `ctx.character` money and `trainer.services` (available service with spell, cost, icon; Era also needs a header row). Call `OpenTrainer()`. | `ClassTrainerFrame`. Click Train and check money/service status. `CloseTrainer()`. |
| Mail | Set `ctx.character` money, `mail.open=true`, `mail.draft={price=30}`, and an inbox row with sender, subject, and icons. | `MailFrame`. Check inbox row and both mail tabs. `CloseMail()`. |
| Merchant | Set `ctx.character` money and `merchant.items` (item ID, name, price, quantity, `numAvailable`, texture, link). Call `ctx.advance(1/32)`. | `MerchantFrame`. Check a purchase and Buyback tab. `CloseMerchant()`. |
| Macro editor | Seed `ctx.character({macros={{name="Editor",icon=134400,body="/say initial"}}})`. Call `MacroFrame_LoadUI()` and `MacroFrame_Show()`. | Edit `MacroFrameText` via `ctx.type`. `HideUIPanel(MacroFrame)` saves. |
| Color picker | Call `ColorPickerFrame:SetupColorPickerAndShow` with RGB, opacity, `hasOpacity`, `swatchFunc`, and `cancelFunc`. | `SetColorRGB` on frame (Era) or `frame.Content.ColorPicker` (Forever), click Okay/Cancel, assert callback values. |

For resize tests, call `SetWidth`, `SetHeight`, or `SetSize` and inspect `OnSizeChanged` layout, visibility, bounds, and clipping at each captured size (repeating the same size fires no second notification). Keep native resize dragging, color-picker swatch input, protected actions, server outcomes, and final pixel rendering in your in-game plan.

### Verify rendered plan cards

Prepare these files for the format 2 rendered handoff gate:

1. Put the Lua test in `MyAddon/tests/` with `scenario`, `predicts`, `ctx.run("start")`, and guarded `ctx.capture(cardID, { Alias = frame })` calls using live frame references.
2. Register the scenario and exact required assertion labels per client in `MyAddon/tests/scenarios.json` (distinct label per card).
3. Add a detecting fault per critical scenario in `MyAddon/tests/faults.json` (all foundation scenarios and, by default, feature scenarios; noncritical features may set `"critical": false` on the review card).
4. Declare `visual:` on every expanded card in `plans/rendered.yaml` ([format 2 schema](authoring-plans.md#declare-rendered-checks)), including `exclude: nonvisual` or `exclude: native-only`. Each selected client needs at least one rendered check.
5. Map every expanded card ID in sibling `plans/rendered.review.json` (format 1; see [RowCheck's review](../examples/RowCheck/plans/rendered.review.json) and [Connect cards to tests](verification.md#connect-cards-to-tests)).
6. Supply local assets with `--art DIR` or `--wow DIR` where required (missing visual dependencies exit `3`).

For an after-action observation, capture immediately after the named assertion before changing state or advancing time:

```lua
if ctx.capture then
    ctx.capture("row.restore", { SelectedLabel = ctx.ns.last })
end
```

For a before-action input card, place the checkpoint before the fallback Lua click:

```lua
local driven = ctx.capture and ctx.capture("row.select", { SelectButton = ctx.ns.selectLast })
if not driven then ctx.click(ctx.ns.selectLast) end
ctx.eq(RowCheckDB.selected, 12, "last row selected")
```

Run the rendered gate:

```sh
ct check-plan MyAddon plans/rendered.yaml --visual --art /path/to/private/art --build-dir build/rendered --out build/rendered.json
```

Inspect `plans[].visual.cases[]` in JSON (and any diagnostic crop saved beside it) plus `build/rendered.junit.xml`. See [Verify the rendered handoff](verification.md#verify-the-rendered-handoff) for exit codes (`0` pass, `1` regression, `2` setup/input error, `3` incomplete evidence).

### Rendered verification rules

During `ct check-plan --visual`, CheckThat's visual observer (`tools/visual/capture.lua`) enforces these strict integrity rules:

- **Target eligibility & binding:** `bindings` must map **only** the card's declared `visual.target` alias (extra or unknown aliases fail) to a single live, visible, addon-created frame anchored under `UIParent` from the current load (frames from a previous load, detached frames, or zero-size/hidden/zero-alpha frames fail).
- **Assertion adjacency:** An `at: after` checkpoint must run immediately after its card's named assertion with the exact same encoded scene, reload epoch, and virtual clock timestamp (`st.now`). An `at: before` checkpoint without `input` must match its following assertion's scene, epoch, and timestamp. Every required card must hit its checkpoint and assertion exactly once.
- **Input integrity (`visual.input`):** The bound button must have a primary `OnClick` handler (unchanged during dispatch), must not have been directly clicked via `ctx.click` or `Button:Click()` before or during the reviewed input, and must receive a browser left-click within `1` UI unit of its center that fires `OnClick` the exact expected number of times (`callbacks: 1`).
- **Observed effect required:** A reviewed browser click must produce an observable effect—either recording a new `CheckThat.Report` fact or changing visible rendered state (excluding template button chrome textures on the clicked button itself). A no-op handler fails with `click had no observed effect`.
- **Read-only checkpoints & completion:** A read-only checkpoint (`at: after`, or `at: before` without `input`) rejects any browser input event, and the Lua test must finish cleanly on the same client build after the browser observes the checkpoint.
- **Session & image bounds:** Interactive `--live` sessions expire after 30 minutes; calibration PNG comparisons require images under 16 MiB, `8192 × 4320`, and 16 million pixels.

## Optional agent setup

Install agent access only if you want to inspect a preview or try a click through Playwright MCP. Automated checks above use the library directly.

- **Toolkit ZIP** — Extract all three skill folders (`ct-test-plan`, `ct-verify`, and `ct-write-tests`) into your agent’s skills directory and follow [Python setup](setup.md#option-a-toolkit-zip-any-editor-or-coding-agent).
- **Source checkout** — Installing skills replaces earlier CheckThat skills for that agent. Use the [same launcher directory](setup.md#3-put-ct-on-your-path) as your other tools.
- **Existing installation** — Reuse working skills and a working server. Run the list command in your agent section before registering anything. If `playwright` is already taken, use a free name such as `checkthat-playwright` in all commands below. Registration can replace an existing configuration.

### Install the optional MCP package

Skip this step if the agent already has a working Playwright MCP connection. Otherwise, use the folder from the browser installation. These commands prepare the same two variables in either shell.

**macOS or Linux**

```sh
CT_BROWSER="$HOME/.local/share/checkthat/browser"
npm install --prefix "$CT_BROWSER" --save-exact @playwright/mcp@0.0.86
CT_MCP="$CT_BROWSER/node_modules/@playwright/mcp/cli.js"
CT_CHROMIUM="$(node -p "require('playwright').chromium.executablePath()")"
```

**Windows PowerShell**

```powershell
$CT_BROWSER = "$env:LOCALAPPDATA\CheckThat\browser"
npm.cmd install --prefix "$CT_BROWSER" --save-exact @playwright/mcp@0.0.86
$CT_MCP = "$CT_BROWSER\node_modules\@playwright\mcp\cli.js"
$CT_CHROMIUM = node -p "require('playwright').chromium.executablePath()"
```

Jump to **[Claude Code](#claude-code)** · **[Codex](#codex)** · **[Antigravity (agy)](#antigravity-agy)**.

## Claude Code

Install into `~/.claude/skills`. Use `/ct-test-plan` to author plans, `/ct-verify` to inspect evidence, and `/ct-write-tests` to write offline tests. The CheckThat plugin provides `/checkthat:plan`, `/checkthat:verify`, and `/checkthat:write-tests` instead.

**Source checkout only, macOS or Linux** — Run from the repository root in a separate terminal. Skip this step for a ZIP, plugin or existing skill install.

```sh
make install-skill AGENT=claude BIN_DIR="$HOME/.local/bin"
```

Check for an existing server first.

```sh
claude mcp list
```

Register the [Claude Code MCP server](https://code.claude.com/docs/en/mcp) for your user account if needed. The command works in the shell or PowerShell session where you set the two paths.

```sh
claude mcp add --scope user --transport stdio playwright -- node "$CT_MCP" --headless --isolated --executable-path "$CT_CHROMIUM"
claude mcp get playwright
```

Open Claude Code and use `/mcp` to check the connection.

## Codex

The installer uses `$CODEX_HOME/skills`, normally `~/.codex/skills`. If Codex discovers [skills](https://developers.openai.com/codex/skills/) under `~/.agents/skills`, use `SKILL_DIR="$HOME/.agents/skills"` instead of `AGENT=codex`. Start a new thread and select `$ct-test-plan`, `$ct-verify`, or `$ct-write-tests`.

**Source checkout only, macOS or Linux** — Run from the repository root in a separate terminal. Skip this step for a ZIP, plugin or existing skill install.

```sh
make install-skill AGENT=codex BIN_DIR="$HOME/.local/bin"
```

Check for an existing server first.

```sh
codex mcp list
```

In the app, open [Codex MCP settings](https://developers.openai.com/codex/mcp/) and add a local stdio server named `playwright`. Use `node` as the command. Enter each of the five lines below as a separate argument. Use absolute paths, including paths with spaces.

```sh
printf '%s\n' "$CT_MCP" --headless --isolated --executable-path "$CT_CHROMIUM"
```

This PowerShell command prints the same five arguments.

```powershell
$CT_MCP, '--headless', '--isolated', '--executable-path', $CT_CHROMIUM
```

Alternatively, register the same server with the CLI. The command works in the shell or PowerShell session where you set the two paths.

```sh
codex mcp add playwright -- node "$CT_MCP" --headless --isolated --executable-path "$CT_CHROMIUM"
codex mcp get playwright
```

## Antigravity (agy)

Install into `~/.gemini/config/skills`. In a new session ask agy to use `ct-test-plan` to author the plan, `ct-verify` to inspect evidence, or `ct-write-tests` to write offline tests.

**Source checkout only, macOS or Linux** — Run from the repository root in a separate terminal. Skip this step for a ZIP, plugin or existing skill install.

```sh
make install-skill AGENT=agy BIN_DIR="$HOME/.local/bin"
```

Check for an existing server first.

```sh
agy mcp list
```

Register [Antigravity MCP](https://antigravity.google/docs/mcp/?tab=cli) only if needed. Check the name carefully because `agy mcp add` updates an existing entry with the same name. The command works in the shell or PowerShell session where you set the two paths.

```sh
agy mcp add --type stdio playwright -- node "$CT_MCP" --headless --isolated --executable-path "$CT_CHROMIUM"
agy mcp list
```

## Check agent access

In the selected agent, ask “Use Playwright MCP to open about:blank and report the page URL.” Confirm that the agent actually used a browser tool. Then start a local preview from the working folder containing `examples/RowCheck`.

```sh
ct test examples/RowCheck --client era --name "last row survives reload" --live --pause-at row.select --render build/preview
```

Give the private session URL only to a trusted local agent. Ask it to click Select row 12, then Resume test. Check that Lua reports a passing selection after reload. Close the preview when done. The isolated browser uses a fresh profile. Keep it separate from signed-in accounts. Keep session URLs, screenshots and game art out of commits and public reports.

To try the same real browser click on a loot drop, pause the LootCheck test at its first checkpoint.

```sh
ct test examples/LootCheck --client era --name "tracked drop survives reload" --live --pause-at loot.track --render build/loot-live
```

Click Emberglass Blade in the live preview, then Resume test. The Lua test checks that the selected ID is 8112 and that its position is restored after reload.

## Troubleshooting

- **Wrong toolkit** — Compare the path in `ct doctor --tools` with this toolkit's folder. Run the PATH step again from the correct root. If Python packages are missing, follow [toolkit setup](setup.md#2-install-the-checkthat-tools).
- **Cannot find Playwright** — Run the version check inside the same terminal as the agent. Restore NODE_PATH there. Installing an MCP server alone may leave the library outside the search path.
- **Browser executable missing** — Install Chromium with the same package as the tests. Recompute CT_CHROMIUM and update the MCP entry after changing browser versions.
- **Missing skill or tool** — Check for duplicate installations, start a fresh session, then ask the agent to list its loaded skills and tools.
- **Incomplete evidence** — Inspect the client, card and check in the JSON report. Supply the missing asset or binding and rerun. Keep the local profile for actual addon evidence.
- **Unexpected browser click** — Use the same fixture, client, scale and checkpoint. Do not force a click through an overlay or replace it with a direct Lua click.
