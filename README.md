# CheckThat

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](docs/images/banner.png)

**[Quick Start](docs/getting-started.md)** · **[Settings & Setup](docs/settings.md)** · **[Commands](docs/commands.md)** · **[FAQ & Troubleshooting](docs/faq.md)** · **[Changelog](CHANGELOG.md)**

---

CheckThat (`/ct`) is a testing toolkit for **World of Warcraft Classic Era** and **WoW Forever** addons: **fast offline Lua unit tests** in a real-surface fake client, and **guided in-game test plans** that verify your addon's logs, facts, and game state automatically.

CheckThat never plays for you. Every in-game action stays a real click or keypress.

![How CheckThat Works: offline Lua testing with the GitHub CLI toolkit and guided in-game testing with the CheckThat addon](docs/images/workflow.png)

## Install & quick start

- **Building an addon?** Follow the [10-minute Quick Start](docs/getting-started.md) to run offline Lua tests (`ct test`) and build your first in-game plan, or see [Set up the tools](docs/setup.md).
- **Running a test plan in WoW?** Install **CheckThat** from CurseForge or Wago (no Python, LuaJIT, or build tools needed):
  1. Log in and type `/ct import`, then pick **CheckThat self-test (built-in)** or paste a `!CT1!` plan string.
  2. Click **Start run**. For each step, follow the instructions and click **Pass**, **Partial**, **Fail**, or **Skip**.
  3. Type `/reload` (or log out) so WoW saves your run. Use `/ct export` if you need to send results to someone else.

<details>
<summary>Manual installation</summary>

1. Download or clone this repository.
2. Copy the `CheckThat/` folder into your WoW AddOns directory:
   - **Classic Era:** `World of Warcraft/_classic_era_/Interface/AddOns/`
   - **WoW Forever:** `World of Warcraft/_classic_beta_/Interface/AddOns/`
3. Restart WoW (or `/reload`) and confirm **CheckThat** is enabled in the AddOns list.

</details>

## Core features

### Offline Lua testing & CI

![Offline CLI Toolkit Preview showing ct test catching a Classic Era vs. WoW Forever API split and ct collect / ct report summarizing in-game run evidence](docs/images/cli-preview.png)

- **Catch Era vs. Forever breaks in seconds (`ct test`).** Loads your `.toc` files against each client's measured API surfaces, enums, events, widgets, and templates, plus automatic Lua 5.1 syntax and nil-read checks. ([Details](docs/addon-tests.md))
- **Simulate real lifecycles offline.** Test `ADDON_LOADED` / `PLAYER_LOGIN`, `/reload`, combat lockdown, `[combat]` state drivers, `C_Timer`, `OnUpdate`, chat filters, slash commands, tooltips, and async item loading—or replay live Blizzard API answers recorded with CTProbe. ([Recipes](docs/recipes.md) · [Recordings](docs/offline-and-recordings.md))
- **Validate plans & build CI reports.** Validate YAML plans (`ct validate`, `ct lines`, `ct replay-flow`) and harvest saved runs into Markdown, JSON, or JUnit XML (`ct collect`, `ct report`, `ct diff`, `ct trend`, `ct coverage`). ([Plans](docs/authoring-plans.md) · [Evidence](docs/harvesting.md))

```lua
-- MyAddon/tests/test_bags.lua — run on both Classic Era and Forever with: ct test MyAddon
local ct = ...

ct.test("counts bag updates and survives /reload", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(MyAddonDB.bags, 1, "bag count")
    ctx.reload()
    ctx.eq(MyAddonDB.bags, 1, "bag count after reload")
end)

ct.test("pauses work in combat", function(ctx)
    ctx.combat(true)
    ctx.eq(InCombatLockdown(), true, "in combat")
end)
```

### In-game test runner

- **Guided step card.** Walks through one step at a time with copyable commands, a combat-safe **Run** button (or optional auto-updating `CT` macro), undo/back/next, and reload-safe progress.
- **Automatic evidence checks.** Verifies debug log lines (including timed sequences and captured values), typed addon facts (`CheckThat.Report`), entry points (`CheckThat.Entry`), live game state, Lua errors, and blocked actions.
- **Categories, tracker & feedback.** Filter or rerun categories in `/ct tracker`, review stored runs on Home, and get optional result sounds and key bindings. ([Feature reference](docs/features.md))

## Essential commands

`/checkthat` works the same as `/ct`.

| Command | What it does |
| --- | --- |
| `/ct` | Open or close the checklist card. |
| `/ct import` | Import a plan string, or open the built-in self-test or a recent plan. |
| `/ct settings` | Open the settings panel (Home, Plans, Appearance, Advanced, About, Profiles). |
| `/ct tracker` | Open or close the Categories window to jump to or rerun categories. |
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
- [10-minute Quick Start](docs/getting-started.md) · [Set up the tools](docs/setup.md) · [Which command proves what](docs/tools-guide.md)
- [Test your addon's Lua (`ct test`)](docs/addon-tests.md) · [Testing cookbook](docs/recipes.md) · [Offline checks & CTProbe](docs/offline-and-recordings.md)
- [Write a plan](docs/authoring-plans.md) · [Make your addon testable](docs/debug-logging.md) · [Collect evidence](docs/harvesting.md)
- [Add CheckThat to an existing addon](docs/adopting.md) · [Coding-agent integration](docs/agent-integration.md) · [Plan skills](docs/skills.md) · [Results format](docs/results-format.md)

### Contributors
- [Contributing](CONTRIBUTING.md) · [Maintain CheckThat](docs/maintaining.md) · [Release checks](docs/test-plan.md) · [Publishing](docs/publishing.md) · [Localization](docs/localization.md) · [Measured contracts](docs/contracts.md)

## Contributing & license

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for local setup (`make test`, `make check`), coding conventions, and the pull request workflow.

Licensed under the [MIT License](LICENSE).
