# CheckThat

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](docs/images/banner.png)

**[Offline coverage](docs/coverage.md)** · **[Quick Start](docs/getting-started.md)** · **[Settings & Setup](docs/settings.md)** · **[Commands](docs/commands.md)** · **[FAQ & Troubleshooting](docs/faq.md)** · **[Changelog](CHANGELOG.md)**

---

Test your addon on **Classic Era** and **WoW Forever** before you log in. CheckThat runs your Lua on both simulated clients, checks the UI in a browser and guides players through checks that need WoW.

[Offline coverage](docs/coverage.md) reaches **99.98% of weighted addon usage** on each client with modeled or measured answers. Event delivery is tracked separately.

CheckThat never plays for you. Every in-game action stays a real click or keypress.

![Lua verifies row 12 was saved. Chromium checks visibility and clicks. A player checks the full label after reloading WoW.](docs/images/workflow.png)

[Track a drop in LootCheck](examples/LootCheck/README.md). Save Emberglass Blade, reload, then replay a scroll bug that hides the right item. Run the same check in WoW to judge the name and gold bookmark with the game’s own fonts.

## Install & quick start

- **First test?** [Set up Python and LuaJIT](docs/setup.md), then [run the starter addon](docs/getting-started.md) without WoW.
- **Want to see what your addon draws?** [Try visual testing](docs/visual-setup.md) with the bundled example. No game files needed.
- **Your own addon?** Run `ct init MyAddon` to add a first test. Run `ct check MyAddon plan.yaml` before you give a plan to a player.
- **Already have tests?** [Verify a workflow](docs/verification.md) on both clients, catch a deliberate defect and read the confidence report.
- **Adding CheckThat to a project?** Start with [repository layout and CI](docs/adopting.md) or the [coding agent procedure](docs/agent-integration.md#procedure).
- **Running a test plan in WoW?** Install **CheckThat** from CurseForge or Wago (no Python, LuaJIT, or build tools needed):
  1. Log in and type `/ct import`, then pick **CheckThat self-test (built-in)** or paste a `!CT1!` plan string. Version 2 plans require CheckThat 1.6.0 or newer.
  2. Click **Start run**. Follow the card. Wait for automatic results. For a manual check, choose **Pass**, **Partial**, **Fail**, or **Skip**.
  3. Type `/reload` (or log out) so WoW saves your run. Use `/ct export` if you need to send results to someone else.

<details>
<summary>Manual installation</summary>

1. Download or clone this repository.
2. Copy the `CheckThat/` folder into your WoW AddOns directory:
   - **Classic Era:** `World of Warcraft/_classic_era_/Interface/AddOns/`
   - **WoW Forever:** `World of Warcraft/_forever_/Interface/AddOns/`
3. Restart WoW (or `/reload`) and confirm **CheckThat** is enabled in the AddOns list.

</details>

## Core features

### Offline Lua testing & CI

![Example CLI results. An item lookup passes on Era and fails on Forever. A saved run keeps 14 items after reload and reports one failure.](docs/images/cli-preview.png)

- Load each TOC, simulate events, timers, combat and reloads, and check the resulting addon state. [See the Lua test reference](docs/addon-tests.md).
- Require named scenarios so a missing test fails CI. Change a copy of the addon to see if the intended assertion catches a [known defect](docs/verification.md#break-the-counter-in-a-copy).
- Run [Blizzard UI code](docs/verification.md#use-blizzard-ui-code) by default (`ct setup --ui-source`) with [delayed server replies and Forever secret values](docs/addon-tests.md#level-11). [Test a Blizzard window](docs/addon-tests.md#test-against-a-blizzard-window) and check [evidence limits](docs/support-rubric.md).

### Visual testing

A row can be selected in Lua and still be hidden below the scroll area. [Preview a test](docs/addon-tests.md#optional-browser-review) with `ct test --render` or use [a version 2 plan](docs/authoring-plans.md#declare-rendered-checks) to catch clipped labels, covered buttons and clicks that miss their target. The browser can drive the addon’s Lua callback. In-game checks stay open for the player.

### In-game test runner

- **Guided step card.** Walks through one step at a time with copyable commands, a combat-safe **Run** button (or optional auto-updating `CT` macro), undo/back/next, and reload-safe progress.
- **Automatic evidence checks.** Background checks can finish while you play. CheckThat verifies debug log lines (including timed sequences and captured values), typed addon facts (`CheckThat.Report`), entry points (`CheckThat.Entry`), live game state, Lua errors, and blocked actions.
- **Categories and results.** Use `/ct tracker` to expand a category with **+**, jump to its first open step with the title or choose **More** for reruns. Choose **Menu → Results** on the card to [review results](docs/features.md#categories-and-the-tracker).

## Essential commands

`/checkthat` works the same as `/ct`.

| Command | What it does |
| --- | --- |
| `/ct` | Open or close the checklist card. |
| `/ct import` | Import a plan string, or open the built-in self-test or a recent plan. |
| `/ct settings` | Open settings on Home. During a run, you can also choose **Menu → Settings** on the card. |
| `/ct tracker` | Open or close Categories. **More** opens the actions for one category. |
| `/ct export` | Show the copyable results string for the current run. |
| `/ct log` | Open the copyable debug report. |

See the full list of in-game and developer commands in [Commands](docs/commands.md).

## Guides & help

### In-game runner
- **[Settings & Setup](docs/settings.md)** — settings pages, profiles, run retention, and key bindings
- **[Commands](docs/commands.md)** — complete `/ct` player and developer slash command reference
- **[FAQ & Troubleshooting](docs/faq.md)** — good-to-know limits, combat/macro rules, privacy, and bug reporting
- **[Troubleshooting](docs/troubleshooting.md)** — common CLI and in-game errors with causes and fixes
- **[Feature reference](docs/features.md)** — detailed in-game behavior and debug log lines

### Addon developers
- [Quick Start](docs/getting-started.md) · [Set up the tools](docs/setup.md) · [Which command proves what](docs/tools-guide.md)
- [Test your addon's Lua (`ct test`)](docs/addon-tests.md) · [Testing cookbook](docs/recipes.md) · [Offline checks & CTProbe](docs/offline-and-recordings.md)
- [Visual testing setup](docs/visual-setup.md) · [Test a rendered card](docs/addon-tests.md#verify-rendered-plan-cards) · [Compare screenshots](docs/addon-tests.md#compare-approved-screenshots)
- [Write a plan](docs/authoring-plans.md) · [Make your addon testable](docs/debug-logging.md) · [Collect evidence](docs/harvesting.md)
- [Add CheckThat to an existing addon](docs/adopting.md) · [Coding-agent integration](docs/agent-integration.md) · [Coding-agent skills](docs/skills.md) · [Results format](docs/results-format.md)

### Contributors
- [Contributing](CONTRIBUTING.md) · [Share how the game answers](docs/journal.md) · [Maintain CheckThat](docs/maintaining.md) · [Release checks](docs/test-plan.md) · [Publishing](docs/publishing.md) · [Localization](docs/localization.md) · [Measured contracts](docs/contracts.md)

## Contributing & license

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for local setup (`make test`, `make check`), coding conventions, and the pull request workflow.

Licensed under the [MIT License](LICENSE).
