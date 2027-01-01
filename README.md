# CheckThat

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](docs/images/banner.png)

**[Quick Start](docs/getting-started.md)** · **[CLI Setup](docs/setup.md)** · **[Lua Testing](docs/addon-tests.md)** · **[Visual Testing](docs/visual-setup.md)** · **[Offline Coverage](docs/coverage.md)** · **[Changelog](CHANGELOG.md)**

---

Test your **World of Warcraft Classic Era** and **WoW Forever** addon before you log in. CheckThat runs your Lua in a fake client modeled from measured game builds and Blizzard's own UI code, verifies layout and clicks in a browser, and guides in-game verification for what only live WoW can prove.

[Offline coverage](docs/coverage.md) reaches **99.98% of weighted addon usage** on each client with modeled or measured answers (event delivery tracked separately). CheckThat never automates gameplay: every in-game action stays a real click or keypress.

![Lua verifies row 12 was saved. Chromium checks visibility and clicks. A player checks the full label after reloading WoW.](docs/images/workflow.png)

## 60-second developer quick start

Requires Python 3.9+ (`PyYAML`, `jsonschema`), LuaJIT, and Git once for Blizzard's UI code ([full setup guide](docs/setup.md)).

```sh
# 1. Verify tools and download Blizzard UI code once per game version (or use CT_TEST_LEVEL=9 without it)
ct doctor --tools
ct setup --ui-source

# 2. Generate a starter test for your addon and run it on Classic Era and WoW Forever
ct init MyAddon
ct test MyAddon --confidence
```

A `ct test` file (`MyAddon/tests/test_bags.lua`) runs a fresh load of your addon on each TOC client:

```lua
local ct = ...

ct.test("counts bag updates and survives /reload", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.slash("/hello")
    ctx.eq(HelloCTDB.bags, 1, "bag count recorded")
    ctx.reload()
    ctx.eq(HelloCTDB.bags, 1, "bag count survives reload")
    ctx.assertClean()
end)
```

Walk through the four curated examples ([`examples/README.md`](examples/README.md))—from `HelloCT` to `LootCheck`, `RowCheck`, and `PaintCheck`—or start with the [Quick Start](docs/getting-started.md).

## Essential CLI commands

| Command | What it does |
| --- | --- |
| `ct init MyAddon` | Scaffold a starter smoke test and run it on each TOC client. |
| `ct test MyAddon [--confidence]` | Run Lua tests on Classic Era and Forever with optional confidence and claim coverage ([reference](docs/addon-tests.md)). |
| `ct test MyAddon --render DIR` | Save an interactive HTML UI timeline to inspect layout, bounds, clipping, and clicks ([visual guide](docs/visual-setup.md)). |
| `ct check MyAddon plan.yaml [--strict]` | Run `validate --strict`, `compile`, `lines`, `test`, `check-plan`, and `verify-addon --offline-only` in order. |
| `ct check-plan MyAddon plan.yaml --visual` | Run the automated Playwright/Chromium handoff gate for format 2 rendered plans. |
| `ct mutate MyAddon` | Mutate addon Lua to measure which edits your `ct test` suite catches ([mutation testing](docs/verification.md#mutation-testing-ct-mutate)). |
| `ct collect --plan plan.yaml --dest evidence` | Collect saved runs and screenshots after `/reload` in WoW ([evidence workflow](docs/harvesting.md)). |
| `ct report --dest evidence --strict` | Generate Markdown, JSON, or JUnit reports with failure excerpts and Lua error call stacks. |

See [Which command proves what](docs/tools-guide.md) for all 30 stable CLI commands and [In-game commands](docs/commands.md) for `/ct` slash commands.

## Core features

### Offline Lua testing & CI

![Example CLI results. An item lookup passes on Era and fails on Forever. A saved run keeps 14 items after reload and reports one failure.](docs/images/cli-preview.png)

- Load each TOC, simulate events, timers, combat lockdown, saved variables, reloads, and character switches ([Lua test reference](docs/addon-tests.md), [Testing cookbook](docs/recipes.md)).
- Run [Blizzard UI code](docs/verification.md#use-blizzard-ui-code) at default [offline level 11](docs/offline-levels.md#level-11) with [delayed shared-server replies](docs/offline-levels.md#shared-server) and [Forever secret values](docs/offline-levels.md#secret-values), or seed state with [character and API fixtures](docs/fixtures.md).
- Gate CI on [required scenarios](docs/verification.md#require-specific-outcomes), [author-selected faults](docs/verification.md#break-the-counter-in-a-copy), [mutation score](docs/verification.md#mutation-testing-ct-mutate), and [stock Blizzard windows](docs/stock-windows.md) ([evidence limits](docs/support-rubric.md)).

### Visual & browser testing

A row can be selected in Lua and still be clipped below the scroll viewport. [Preview a test](docs/visual-setup.md#optional-browser-review) locally with `ct test --render` (no Playwright required), drive a paused test interactively with `--live`, or run [version 2 rendered plan checks](docs/authoring-plans.md#declare-rendered-checks) with `ct check-plan --visual` to verify text fit, visibility, and pointer clicks that invoke your Lua callback (`ct visual` is available for maintainer/preview baseline comparisons). In-game checks stay open for final native rendering.

### In-game test runner

- **Guided step card (`/ct`).** Walks through one step at a time with copyable commands, a combat-safe **Run** button (or optional auto-updating `CT` macro), undo/back/next, and reload-safe progress.
- **Automatic evidence checks.** Background checks settle while you play, verifying debug logs (including timed sequences and captured values), typed facts (`CheckThat.Report`), entry points (`CheckThat.Entry`), snapshots (`CheckThat.Snapshot`), read-only game-state probes, Lua errors, and blocked actions.
- **Categories & results (`/ct tracker`).** Expand categories, jump to open steps, rerun failed steps, and review verdicts under **Menu → Results** ([Feature reference](docs/features.md)).

### Running a test plan in WoW (testers)

Testers only need the **CheckThat** addon from CurseForge or Wago (no Python, LuaJIT, or build tools):

1. Log in and type `/ct import`, then choose **CheckThat self-test (built-in)** or paste a `!CT1!` plan string (version 2 plans require CheckThat 1.6.0+).
2. Click **Start run**, follow each card, wait for automatic checks, or record **Pass**, **Partial**, **Fail**, or **Skip** on manual checks.
3. Type `/reload` (or log out) so WoW writes saved variables. Use `/ct export` if sharing results manually.

<details>
<summary>Manual in-game addon installation</summary>

1. Download or clone this repository.
2. Copy `CheckThat/` into your WoW AddOns folder:
   - **Classic Era:** `World of Warcraft/_classic_era_/Interface/AddOns/`
   - **WoW Forever:** `World of Warcraft/_forever_/Interface/AddOns/`
3. Restart WoW (or `/reload`) and confirm **CheckThat** is enabled.

</details>

## Documentation

### Addon developers (primary)
- **Start here:** [Quick Start](docs/getting-started.md) · [CLI & environment setup](docs/setup.md) · [Examples walkthrough](examples/README.md) · [Which command proves what](docs/tools-guide.md)
- **Offline testing:** [Test your addon's Lua (`ct test`)](docs/addon-tests.md) · [Testing cookbook](docs/recipes.md) · [Offline levels, shared server & secrets](docs/offline-levels.md) · [Character & API fixtures](docs/fixtures.md) · [Offline test changelog](docs/offline-changelog.md)
- **Visual testing:** [Visual & browser testing](docs/visual-setup.md) · [Blizzard windows](docs/stock-windows.md) · [Verify rendered plan cards](docs/visual-setup.md#verify-rendered-plan-cards) · [Compare screenshots (preview)](docs/visual-setup.md#compare-approved-screenshots)
- **Verification & plans:** [Verify an addon on both clients](docs/verification.md) · [Write a plan](docs/authoring-plans.md) · [Offline plan checks & CTProbe](docs/offline-and-recordings.md) · [Make your addon testable](docs/debug-logging.md) · [Collect evidence](docs/harvesting.md) · [Results format](docs/results-format.md)
- **Adoption & coding agents:** [Add CheckThat to an existing addon](docs/adopting.md) · [Coding-agent integration contract](docs/agent-integration.md) · [Coding-agent skills](docs/skills.md) · [Troubleshooting](docs/troubleshooting.md)

### In-game runner reference
- [In-game commands (`/ct`)](docs/commands.md) · [In-game settings & profiles](docs/settings.md) · [Feature reference](docs/features.md) · [FAQ](docs/faq.md)

### Contributors & maintainers
- [Contributing](CONTRIBUTING.md) · [Architecture](docs/architecture.md) · [Share how the game answers](docs/journal.md) · [Measured contracts](docs/contracts.md) · [Support rubric](docs/support-rubric.md) · [Browser renderer decisions](docs/visual-decisions.md) · [Maintain CheckThat](docs/maintaining.md) · [Release checks](docs/test-plan.md) · [Publishing](docs/publishing.md) · [Localization](docs/localization.md)

## Contributing & license

Outside contributions are welcome—bug reports, simulator fixes, game recordings, cookbook recipes, and docs improvements. See [CONTRIBUTING.md](CONTRIBUTING.md) for local setup, coding conventions, and the pull request workflow.

Licensed under the [MIT License](LICENSE).
