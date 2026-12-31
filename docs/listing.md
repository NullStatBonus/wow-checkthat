# Store listing

This page has the text and field values for the CurseForge and Wago projects. Both TOC files already have the project IDs (`## X-Curse-Project-ID`, `## X-Wago-ID`). To release, see [publishing.md](publishing.md).

## Fields

| Field | Value |
|---|---|
| Project name | CheckThat |
| Slug / URL name | checkthat |
| Summary (one line, keep under 250 characters) | Test Classic Era and WoW Forever addons with guided in-game checks. The GitHub toolkit tests Lua and checks layouts and clicks in a browser. |
| Main category | Development Tools |
| Additional categories | Libraries, Miscellaneous |
| Game versions | Classic Era (1.15.x) and WoW Forever (1.60.x). The packager reads `## Interface` from each TOC: 11509 for `CheckThat_Vanilla.toc`, 16001 for `CheckThat_Camelot.toc`. |
| License | MIT |
| Source code URL | `https://github.com/NullStatBonus/wow-checkthat` |
| Issues URL | `https://github.com/NullStatBonus/wow-checkthat/issues` |
| Relations | Optional: BugGrabber (works standalone without it). Ace3, LibDeflate, and LibThatThat libraries are bundled. |
| Tags | testing, developer, qa, unit tests, test plan, debug, logging, classic, forever |
| Release type | Release (use Beta for pre-release tags) |
| Changelog | Taken from `CHANGELOG.md` by the packager; nothing to type. |
| Donations | none |

## Description

Paste this into the description box (CurseForge and Wago both take Markdown or HTML; use the Markdown editor if offered). Image URLs point to `main` on GitHub so they render automatically on both sites once merged.

---

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/images/banner.png)

CheckThat (`/ct`) is the in-game runner for a complete World of Warcraft Classic Era and WoW Forever addon testing toolkit. It turns manual test checklists into a compact in-game card that walks through one step at a time while automatically checking your addon's debug logs, reported facts, game state, and Lua errors.

CheckThat never plays for you. Every in-game action stays a real player click or keypress.

![Lua verifies row 12 was saved. Chromium checks visibility and clicks. A player checks the full label after reloading WoW.](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/images/workflow.png)

- **Building an addon?** Pair this addon with the open-source CLI toolkit on GitHub (`https://github.com/NullStatBonus/wow-checkthat`) to run fast offline Lua unit tests (`ct test`), catch Era vs. Forever API splits, record real Blizzard API answers, and generate CI reports. Start with the [10-minute Quick Start](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/getting-started.md) or the [Testing Cookbook](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/recipes.md).
- **Testing an addon in WoW?** Install CheckThat, type `/ct import`, and paste the `!CT1!` plan string an author sent you or pick **CheckThat self-test (built-in)**. Enlarge the import window to see more of a long plan. Version 2 plans need CheckThat 1.6.0 or newer. You do not need any external tools.

### For addon developers (GitHub toolkit)

Use the [developer toolkit](https://github.com/NullStatBonus/wow-checkthat) to run Lua and browser checks. Install the addon in WoW to check the live result.

![Example CLI results. An item lookup passes on Era and fails on Forever. A saved run keeps 14 items after reload and reports one failure.](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/images/cli-preview.png)

- **Fast offline Lua unit tests (`ct init`, `ct test`, `ct check`).** Run `ct init MyAddon` to scaffold a first test and `ct test` to load your addon's `.toc` files in a fake Classic Era and WoW Forever client—at default offline level 11 with pinned Blizzard UI code (`ct setup --ui-source`), delayed server replies, and Forever secret values. Use `--confidence` to check simulation assumptions, `--watch` while editing, and `ct check` as a single CI/handoff command.
- **Rendered visual checks (`ct test --render`, `ct check-plan --visual`).** Inspect offline widget captures in a browser without Playwright, or run automated Chromium checks on version 2 plans for text fit, clipping, paint, and pointer clicks. Existing version 1 plans still work.
- **Real addon lifecycles offline.** Simulate TOC load order, `SavedVariables`, `/reload`, character switching (`SavedVariablesPerCharacter`), combat lockdown, `[combat]`/`[mod]` state drivers, `C_Timer`, `OnUpdate`, `StaticPopup_Show`, chat filters, slash commands, scanning tooltips, and async item-data loading.
- **Automatic Lua 5.1 & nil-read checks.** Scans every file your TOC loads for LuaJIT syntax that WoW's Lua 5.1 rejects, and flags globals read as `nil` to surface typos early.
- **Replay real Blizzard API answers (CTProbe).** Capture live return values once in game with the bundled CTProbe addon (`/ctp record`) and replay them as offline mocks in `ct test` and `ct offline` instead of hand-guessing multi-return APIs.
- **YAML test plans & pre-run checks.** Write in-game plans in YAML, validate log assertions against your Lua source (`ct lines`), dry-run step flows on both clients (`ct replay-flow`), and compile compact `!CT1!` import strings (`ct compile`).
- **Evidence harvesting & CI reports.** Collect WoW's saved variables (`ct collect`) into Markdown, JSON, or JUnit XML reports (`ct report --strict`), catch regressions (`ct diff`), track flaky steps across versions (`ct trend`), measure command/setting/spec coverage (`ct coverage`), compare offline predictions against live runs (`ct drift`), or inspect runs in an interactive terminal viewer (`ct browse`).
- **Stable public Lua integration API (API 5).** Publish typed facts (`CheckThat.Report`), expose callable test functions (`CheckThat.Entry`, plus combat-aware `step.suite` batches), share bounded in-memory state (`CheckThat.Snapshot`), toggle test settings automatically when runs start or end (`CheckThat.OnRun`, `CheckThat.ActiveRun`), and declare slash commands (`CheckThat.Commands`)—all optional and safe to guard when CheckThat is not installed.
- **Optional coding-agent skills.** Write offline unit tests with `ct-write-tests`, draft test plans with `ct-test-plan`, and verify collected runs with `ct-verify`. Install without cloning via the Claude Code plugin (`claude plugin marketplace add NullStatBonus/wow-checkthat`) or the agent-neutral toolkit zip attached to each GitHub release.

**Developer guides on GitHub:**
- [10-minute Quick Start (`HelloCT`)](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/getting-started.md)
- [Test your addon's Lua (`ct test`)](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/addon-tests.md)
- [Run a visual test in Chromium](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/visual-setup.md)
- [Testing Cookbook (copy-pasteable recipes)](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/recipes.md)
- [Write an in-game plan](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/authoring-plans.md)
- [Offline plan checks & CTProbe recordings](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/offline-and-recordings.md)
- [Make your addon testable](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/debug-logging.md)
- [Which command proves what](https://github.com/NullStatBonus/wow-checkthat/blob/main/docs/tools-guide.md)

### In-game test runner features

- **Settings from the card.** Choose Menu → Settings during a run. Open the same six settings pages through a resizable sidebar or compact selector. Each page shows the active profile below the window title. Your current step and results stay in place.
- **Guided step card.** Shows one step at a time—collapsible setup, action checklist checkboxes, commands you can select and copy, expected result, and live checks that turn green as your addon logs activity. Survives `/reload` and keeps your place.
- **Automatic & player-judged verification.** Mark steps **Pass**, **Partial**, **Fail**, or **Skip**, move back/forward, undo, or redo. Automatic steps record their own pass/fail when checks settle (or wait for a timeout); startup (`async`) steps settle at run start; class/profession steps skip cleanly on other characters. Your click always wins.
- **Rich evidence checks.** Verify exact or pattern log lines, ordered log sequences with `within` timing limits, typed addon facts (`between`, `approx`, `type`, `in`, counts), bounded snapshots (`CheckThat.Snapshot`), values captured in one step and checked in a later step (`capture`, even across `/reload`), and addon entry-point calls or combat-aware `suite` batches.
- **Live game state, Lua errors & blocked actions.** CheckThat observes the game error window during runs and reports script execution limits. Background checks continue when you close the card or review a past result. Check money, free bag slots, item counts, frame visibility/text/rect/overlap/alpha/strata/texture/enabled state, CVars, tooltip lines, secure/taint checks, Hearthstone bind location, and combat state without custom logging. Automatically records Lua errors (with short call stacks) and blocked/forbidden actions while a run is open.
- **Combat-safe Run button & optional CT macro.** Click **Run** to execute up to four allowed step commands in order (automatically hidden in combat). Optionally keep a `CT` macro synced to the current step so you can play through a plan with one macro key and optional verdict key bindings.
- **Categories and progress.** Pick categories before you start. In `/ct tracker`, use **+** to see the checks indented under a category, select a title to jump or use **More** (•••) for reruns. Choose **Menu → Results** on the card to review results. Background checks can finish while the card is closed.
- **Clear result feedback & cues.** Each result flashes briefly before fading to the next step, accompanied by distinct optional sounds (with samples in Appearance and playback while the card is hidden) and amber post-step cleanup reminders.
- **Run history, transparency & profiles.** View, reopen, export, or delete stored runs from **Past runs** on Home. The read-only result list and copy windows keep the active checklist in place. Before starting, the start screen lists which addon variables a plan reads and which slash commands it offers. Choose a theme (`LTT Classic` or `Black`), and set size, background opacity, text opacity, and named, per-character, or shared profiles.
- **Commands:** `/ct`, `/ct settings`, `/ct import`, `/ct start [addon]`, `/ct focus`, `/ct categories`, `/ct tracker`, `/ct run <category or step id>`, `/ct rerun <category or failed>`, `/ct end`, `/ct export`, `/ct log`, `/ct census` (`/checkthat` works the same as `/ct`).

### Good to know

- Works on **WoW Classic Era** and **WoW Forever**. Install like any addon by placing the `CheckThat` folder in `Interface/AddOns/`.
- Results are saved to disk when you `/reload` or log out, along with the tested addon's version for cross-version comparisons.
- Keeps the newest 20 runs by default. Choose 5 to 100 under **Advanced → Runs & macro**. Each character’s active run stays available.
- The **Run** button hides automatically in combat and returns when combat ends. Steps never automate input, and `/script`, `/run`, and `/dump` are always blocked.
- Better with (all optional): **BugGrabber** and **BugSack** for full error displays—CheckThat detects BugGrabber automatically and gives the same error and blocked-action checks with or without it.
- Optional key bindings for Pass, Partial, Fail, and Skip live under **Key Bindings > AddOns > CheckThat** (unbound by default).
- Report bugs or request features in the [GitHub issues](https://github.com/NullStatBonus/wow-checkthat/issues).
