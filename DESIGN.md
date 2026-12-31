# CheckThat presentation and interaction design

This document defines CheckThat's visual, interaction, and help-text contract for in-game windows, the checklist card, settings pages, and slash commands.

## 1. Product principles

1. **Explain each decision.** State the page purpose, settings scope, and next action. Keep the text short.
2. **Stay recognizably native via LibThatThat.** Build addon presentation through public `LibThatThat-1.0` controls and native tooltip chrome (enforced by `tools/check_ltt.py`, which disallows direct `AceGUI-3.0`, `AceConfigDialog-3.0`, `StaticPopup_Show`, `UIDropDownMenu_Initialize`, and raw control creation in host Lua). Keep data, decisions, and protected actions in the host. Do not reskin the game.
3. **Keep the interface compact.** The checklist card is small, movable, and collapsible. It must not cover the thing under test.
4. **Use color for meaning.** Name a result as well as coloring it. Amber means missing evidence or a post-step cleanup reminder, not an error.
5. **Preserve player choices.** Disabled controls keep their values. Switching profile copies nothing.
6. **Never play for the player.** Every protected action stays a real player click or keypress.
7. **Remain independently installable.** Missing APIs and other addons give an explained fallback, not a Lua error.

### Help text: ASD-STE100

Write player-facing help text using ASD-STE100 Simplified Technical English:

- One instruction or fact per sentence.
- Command verb first for instructions.
- At most 20 words per sentence.
- Active voice and simple tenses.
- The exact same word for the same control everywhere.
- No contractions, no Markdown, and no internal jargon.

Standard troubleshooting wording: **Turn recording on. Repeat the problem. Open the report. Press Ctrl+A, then Ctrl+C to copy it. Turn recording off.**

## 2. Settings window

The shared settings window uses a navigation sidebar and a scrolling content pane. At narrow widths, navigation uses a page selector.

| Element | Decision |
| --- | --- |
| Standalone initial window | 940 x 620 logical units (`lib.NewSettingsWindow` default; form column max width 600) |
| Window title | CheckThat |
| Navigation | Shared sidebar or page selector; resizable; content scrolls |
| Sliders | LTT range controls with optional exact numeric input fields |
| Action buttons | Fitted to labels; related actions left to right, wrapping when needed |
| Booleans | LTT checkbox controls |
| Body text | Full width, theme text color (default `#FFF0CF` on card / theme style), wrapped |
| Secondary text | Grey `#AAAAAA`, small |

The game's Options > AddOns > CheckThat launchers open the same shared pages.

### Pages

| Order | Page | Purpose |
| --- | --- | --- |
| 1 | Home | Current/viewing run status and category summary, open checklist, View results, Export results, Return to active run; Past runs (selector, summary details, open, export, delete) |
| 2 | Plans | Import or pick a recent plan, choose categories (24 per page with Previous/Next), Start run, Unload plan |
| 3 | Appearance | Three tabs: **Theme** (theme picker, shared-theme toggle, background color, size, opacities, Default look), **Card** (scale, background/text opacity with exact fields, Lock position, Show sample, Reset position, Default look), **Sound** (Play result sounds, cue picker, Play sample, Volume channel) |
| 4 | Advanced | Three tabs: **Runs & macro** (Runs to keep 5–100 with exact field, Keep the CT macro), **Self-check** (Run addon self-checks after login), **Debug** (Record debug information, Show debug report) |
| 5 | Profiles | Shared page with Switch profile, Reset Profile, New, Existing Profiles, Copy From and Delete a Profile |
| 6 | About | Two tabs: **About** (name, version, purpose, inline **Libraries** table comparing embedded and active providers) and **CLI** (offline commands overview) |

Every page works when opened directly (`/ct settings <page>`). Each page starts with a heading, a purpose of one or two short sentences, then sections per task.

### Scope

Settings use the shared **Default** profile until the player chooses another on the Profiles page. Show `Profile: <name>` under the window title on every page. Refresh the label when the profile changes. Use the shared Profiles renderer for every entry point. Its three sections contain six controls and stack their labels and actions at narrow widths. The shared renderer confirms Switch, Reset, Copy and Delete once. New creates and selects a unique name on Okay or Enter. Only unused named profiles can be deleted. If the shared Profiles API is unavailable, explain this on the page and keep other settings usable. A cancelled, closed or stale confirmation makes no changes. Each login prints `Profile in use: <name>.` and each profile switch prints `Profile changed. Profile in use: <name>.` in chat. A switch, copy, or reset preserves the debug recording switch so active troubleshooting is never interrupted. Plans, runs, **Runs to keep**, and the debug log are account-wide and never copied between profiles.

## 3. The checklist card

- **Start screen and import.** Importing a plan opens the card with the plan title, the step count for this game client, privacy/command notices on separate lines (`Reads: ...`, `Run buttons: ...`, `No Run button, as the addon has not registered them: ...`), category checkboxes (or **Choose categories** when there are more than 8 categories), and **Start run**. The import window has a paste box whose hint names the **Choose a plan** dropdown listing **CheckThat self-test (built-in)** first, followed by up to 8 recent plans newest first.
- **Step layout (top to bottom):**
  1. Header: CheckThat title, **Menu** with a caret (Import..., Settings, End run..., Clear plan..., Results), `<` / `>` step navigation, collapse (`-`/`+`), and close.
  2. Shared 3-unit outcome strip with a state caption and checked count. **Categories** sits alongside for multiple categories. Only the body scrolls when it overflows by at least one unit.
  3. Step title (largest and heaviest text; up to 2 lines expanded, 1 line collapsed with `...` and a full-title hover tooltip).
  4. Optional amber cleanup reminder from the previous step (`First, after the last step: ...`).
  5. Folding Setup line (setup, preamble at run start, and section intro; opens automatically on first visit). Blocked requirements stay visible outside it.
  6. **Do** in a 62-unit label column as a sentence, or one LTT checkbox (`lib.NewControl(..., { kind = "check", width = 28 })`) per listed action (player's own checklist; ticks never record a result).
  7. Up to four command links under **Do** open a read-only copy window. Show identical instructions only once. Keep the secure **Run** button beside the first command.
  8. Grey hint line (Reloaded, Print Screen, reload request, or macro-too-long notice).
  9. **Expect** as a sentence, or one clickable LTT checkbox per listed result (1–6 items; records `expectTicks` per attempt without recording a verdict).
  10. Required checks under a small green heading: **Automatic checks** (or **Automatic checks (CheckThat records the result)** on an `auto` step). A check judged at the result shows `(checked when the step gets its result)`. Live checks use stock ReadyCheck icons; an `auto` step with a timeout shows seconds remaining. Steps without checks show no heading.
  11. Amber evidence line only when evidence is missing (`Unverified: <reason in plain words>...`; a debug-log hint names the addon under test; an unknown reason says `check /ct log for details`), or amber error-detection warning when nothing can detect Lua errors.
  12. `+ Add note` link that opens the per-attempt note field.
  13. Pinned verdict row (26 units high, colored underlines for the four verdicts): **Pass**, **Partial**, **Fail**, **Skip**, and **Undo**. Each result button has a one-sentence `GameTooltip` on hover that says what the result means (optional key bindings under Key Bindings > AddOns > CheckThat, unbound by default).
- **Finished step view.** Navigating back to a finished step shows what was recorded (and whether CheckThat recorded it automatically or at run start), plus a **Redo this step** button (except for inapplicable steps).
- **Result pause and cues.** After every result that advances the run (while the card is shown and expanded, and not unverified), the card holds the step title, the result as one large colored word (`Passed` green, `Partial` amber, `Failed` red, `Skipped` grey), `"Recorded by you"` or `"Recorded by CheckThat"`, any note, and any post-step `Then:` cleanup in amber, fading from alpha `1.0` to `0.4` over 3 seconds before showing the next step (a plan's `resultPause` shortens this for automatic results only). Clicking `<`/`>` ends the pause; a verdict press during the pause advances without judging the next step. `Card.ResultSound(step, verdict, by)` selects a distinct bundled sound (`tick`, `chime-up`, `chime-down`, `attention`, `finish`) through `Sound.For` and plays it through `Sound.Cue` on the volume channel chosen in Appearance (SFX by default)—including while the card is hidden or collapsed—controlled by **Play result sounds** (`card.sound`, on by default).
- **Fonts.** Stock Blizzard fonts: the title uses `GameFontHighlightLarge` 2 points larger with an outline (via `CreateFont`, falling back to `GameFontHighlightLarge` if unavailable), `GameFontHighlight` (default `#FFF0CF` or the active LTT theme's `style.text`) for Do and Expect, and `GameFontHighlightSmall` (`#AAAAAA`) for headers, labels, hints, Setup, and Add note.
- **Collapsed and completed states.** Collapsed, the card is a 280-wide strip showing the step title, run status and checked count. When a run ends or completes, the card shows passed, partial, failed, and skipped counts, handoff text, **Results**, **Export results**, and **Start screen** (or **Import a plan** after Clear plan). The text leads with `/reload` or log out to save the run.
- **Window chrome and opacity.** Default position right of center, 380 wide, draggable, position saved; **Lock position** disables dragging and **Reset position** restores it. Background fill comes from the chosen theme at the chosen opacity (Classic for new profiles; profiles from before the themes keep pure black); nothing (no fill, border, or texture) is drawn at `0`. Menus, confirmations and the import box use the same theme fill. Text opacity is independent and applies to card text and tracker graphics.
- **Tracker and Categories window.** With 2–8 categories, the 3-unit bar splits into one segment per category in plan order, showing green/yellow/red portions side by side over a dim-blue (untested) or grey track, with hover tooltips only (no click). Above 8 categories, the card shows a single overall bar. Clicking **Categories** (or `/ct tracker`) opens a movable secondary window (14 rows per page, mouse wheel and `<`/`>` paging, expandable `+`/`-` step rows, row action menu, remembers open state and position across `/reload`). Colors: blue = untested / in progress, yellow = partial or unverified, red = failed, green = passed, grey = all skipped or not picked.
- **Combat safety.** The secure **Run** button is its own top-level frame anchored to `UIParent`, created and updated only out of combat, with a `[combat] hide; show` state driver while a step has allowed commands. Evidence capture arms when the step appears, before the player acts.

## 4. Commands and diagnostics

All commands work under `/ct` and `/checkthat`:

- **Core settings & diagnostics:** `settings [page]`, `help [topic]`, `status [topic]`, `get <key>`, `set <key> <value>`, `debug on|off`, `log`, `log clear`, `checkerrors`, `version`.
- **Runner & categories:** `import`, `start [addon]`, `focus <addon> <client> <version> <categories> <checksum>`, `end`, `pass [note]`, `partial [note]`, `fail [note]`, `skip [note]`, `undo`, `back`, `next`, `export`, `macro`, `reload`, `categories`, `tracker`, `run <category or step id>`, `rerun <category or failed>`.
- **Developer/internal commands:** `macrorun <step id>`, `fact`, `selftest facts|error`, `sound <name>`, `census`.

UI and commands share validators in `CheckThat/Core/Settings.lua`. Unknown keys, bad values, and surplus input are rejected without writes. Public setting keys are:

- `card.scale` (`25`–`250`)
- `card.background-opacity` (`0`–`100`)
- `card.text-opacity` (`0`–`100`)
- `card.locked` (`on` or `off`)
- `card.sound` (`on` or `off`)

The debug report (`/ct log`) prints every saved setting, the active profile, stored run/plan counts, saved-data revision, active run status, plan reads/commands, error/blocked counts, failures, and recorded debug lines.

## 5. Intentional choices and validation

- **Direct drag-and-lock.** The card is dragged directly and locked via **Lock position**, rather than using a separate Move/Done/Cancel edit mode.
- **No preview/demo mode.** Importing the built-in self-test (**CheckThat self-test (built-in)** in `/ct import`) lets players inspect and try the real checklist safely.
- **Automated validation.** `make test`, `make check` (including `tools/check_ltt.py`), and change gates (`make gates`). `tests/test_smoke.lua` loads the whole TOC with the real Ace3 libraries; `tests/test_options_ltt.lua`, `tests/test_card_ltt.lua`, and `tests/test_tracker_picker_ltt.lua` verify LTT UI flows; `tests/test_combat.lua` exercises protected-frame rules; `tests/test_locale.lua` enforces localization rules; `tests/test_readme.lua` verifies the `docs/commands.md` command list; and `tests/test_docs_settings.lua` checks `docs/commands.md` and `docs/settings.md`. Live client checks are listed in [docs/test-plan.md](docs/test-plan.md).
