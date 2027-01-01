# CheckThat — Write a plan

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

A CheckThat plan is a YAML file that defines the in-game steps a tester runs in WoW, the evidence CheckThat verifies automatically, and an optional `offline:` block for fake-client checks. `ct compile` turns the YAML file into a `!CT1!` string that CheckThat imports in game.

All commands below use `ct` ([Set up the tools](setup.md)). For `offline:` blocks, Lua hooks, and recording real WoW API calls with CTProbe, see [Offline plan checks and recordings](offline-and-recordings.md).

## Quick YAML cheat sheet

| Feature | YAML keys | Notes |
| --- | --- | --- |
| **Step actions** | `action: { kind: manual \| copy-slash \| secure-macro \| reload \| wait-event, text, commands }` | `text` can be a string or a 1–6 item checklist (`manual`). Max 4 commands behind **Run**. |
| **Step options** | `auto: true`, `timeout: 5..300`, `async: true`, `background: true`, `reload: after_action`, `screenshot: true`, `cleanup`, `clients`, `cases` | `async: true` checks once at run start. `background: true` keeps checking during the run. `cases` expands `{{var}}` templates. |
| **Log check** | `kind: log`, `source`, `equals` \| `contains` \| `pattern`, `absent`, `count: { min \| max \| exactly }`, `scope: attempt \| session \| run`, `capture` | `capture: name` carries a matched value to `{name}` in later steps. |
| **Ordered log check** | `kind: log-sequence`, `source`, `sequence: [{ contains \| equals \| pattern, within }]` | `within: 1..600` seconds requires `format: entries` timestamps. |
| **Fact check** | `kind: fact`, `source: facts`, `addon`, `key`, `op`, `value`, `tolerance`, `which: last \| any \| all`, `count` | Operators: `eq`, `ne`, `gt`, `ge`, `lt`, `le`, `between`, `approx`, `in`, `matches`, `contains`, `type`, `exists`, `missing`. |
| **Game state probe** | `kind: state`, `probe`, `op`, `value` | Probes: `addon-loaded`, `global-value`, `frame-shown`, `money`, `bag-free-slots`, `item-count`, `frame-text`, `bind-location`, `in-combat`, plus revision 5 probes (`frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, `is-secure`). |
| **Snapshot check** | `kind: snapshot`, `addon`, `key`, `path`, `op`, `value` | Reads a bounded in-memory table published by `CheckThat.Snapshot` (revision 5). |
| **Entry call & suite** | `call: { addon, entry, args }`, `suite: [{ addon, entry, args }]` | Works on `auto` and player-judged steps; records `[addon] entry.<name>=<result>`. `suite` runs 1–20 combat-aware entries (revision 5). |
| **Quick automatic steps** | `resultPause: 0` at the top of the plan | Seconds (0 to 3) the card shows a result that CheckThat recorded. With 0 the next step opens at once. Below 0.5 CheckThat also looks at automatic steps ten times a second and plays no sound for each pass. Your own results keep the 3 seconds, so a double press never judges the next step. CheckThat 1.8.1 and older ignore the key. |
| **Visual checks** | `ct: 2`, `visual: { target, at, checks }` or `visual: { exclude }` | Every expanded step needs a declaration. See [Declare rendered checks](#declare-rendered-checks). |

## Minimal plan

Here is the two-step plan from the `HelloCT` starter addon (`examples/HelloCT/plans/hello.yaml`). It checks the addon version and resets the counter first, tests a live bag update second, and keeps its `offline:` block at `level: 9` so it can run without Blizzard UI source (declare `level: 11` on new offline blocks when Blizzard UI source is installed via `ct setup --ui-source`):

```yaml
ct: 1
kind: plan
addon: HelloCT
title: HelloCT in-game test plan
purpose: feature
preamble: |-
  Play any character on either client, out of combat. Install HelloCT beside CheckThat. The first step checks the version, because an older copy gives results that mean nothing, and sets the bag count to 0. Stop there if it fails.
commands:
- /hello
logs:
  facts:
    global: CheckThatDB
    path: global.facts
    format: strings
    cap: 100
requirements:
  loaded:
    text: HelloCT is loaded
    probe: addon-loaded
    name: HelloCT
sections:
- id: s1
  title: Bag updates
  requires:
  - loaded
  steps:
  - id: hello.version
    title: Check the HelloCT version
    action:
      kind: copy-slash
      text: /hello reset
    expect: 'Chat shows "HelloCT: 0 bag updates". The card records the result by itself.'
    verify:
    - assertions
    auto: true
    timeout: 120
    assertions:
    - kind: fact
      source: facts
      addon: HelloCT
      key: version
      op: ge
      value: 100
      label: HelloCT is 0.1.0 or newer
    - kind: fact
      source: facts
      addon: HelloCT
      key: bags
      op: eq
      value: 0
      label: The bag count starts again from 0
    notes: The fact is major*10000 + minor*100 + patch, so 0.1.0 is 100. The reset makes the next step prove a new bag update, not one from login or an earlier session.
  - id: hello.bags
    title: Move an item in your bags, then count
    action:
      kind: manual
      text:
      - Open your bags and move any item to another slot.
      - Click Run.
      commands:
      - /hello
    expect: Chat says "HelloCT:" and a number of bag updates that is 1 or more. The card records the result by itself.
    verify:
    - assertions
    auto: true
    timeout: 180
    assertions:
    - kind: fact
      source: facts
      addon: HelloCT
      key: bags
      op: ge
      value: 1
      label: At least one bag update was counted
offline:
  toc: HelloCT/HelloCT_Vanilla.toc
  level: 9
  tocs:
    era: HelloCT/HelloCT_Vanilla.toc
    forever: HelloCT/HelloCT_Camelot.toc
  steps:
  - label: The count starts at 0
    call: { addon: HelloCT, entry: count }
    returns: [0]
  - label: A bag update reaches the handler
    event: { name: BAG_UPDATE, args: [0] }
  - label: The count is 1
    call: { addon: HelloCT, entry: count }
    returns: [1]
```

## Workflow

Run these steps from the folder that holds your addon folder (for example the parent of `HelloCT/` or your addon repository root):

1. **Draft the plan.** Write a YAML file in `plans/`, ask a coding agent with [Coding-agent skills](skills.md) to interview you and draft it, or convert an existing Markdown checklist to a starting draft:

   ```sh
   ct from-md docs/my-checklist.md --addon MyAddon -o plans/myaddon.yaml
   ```

   Treat a converted Markdown file as a list to trim down, not a final plan (see [Keep a plan short](#keep-a-plan-short)).

2. **Validate the plan.**

   ```sh
   ct validate plans/myaddon.yaml --addon-src MyAddon
   ct validate plans/myaddon.yaml --addon-src MyAddon --specs openspec/specs --strict
   ```

   `ct validate` checks the schema and cross-field rules. Pass `--strict` in CI to fail (exit `1`) on warnings as well as errors, and `--specs <dir>` to verify every `covers:` requirement name against your `openspec/specs/*/spec.md` files. It fails on a step that asserts its own result line. It warns when:
   - the first step does not check the addon's version;
   - the plan has more than 25 steps or a section has more than 10 (each `cases` entry counts as a step);
   - player-facing text (`action.text`, `setup`, `expect`) refers to a step by number or id instead of what the player did (add `on purpose` in `notes` if the game itself displays the id);
   - the first step's version check accepts an older build than the TOC's `## Version:` (when `--addon-src` is passed or `offline.toc` exists);
   - a plan that sets `purpose` puts a slash command in `action.text` or `expect`, mentions logs in `expect`, exceeds 12 steps on a `foundation` plan, packs multiple sentences into a single `action.text`/`expect` string, writes player sentences over 25 words, leaves a step manual when it has required assertions and no `notes`, omits a button press (`Press Pass.`) from a manual step's `expect`, or sets `timeout` above 60s on an absence step without `notes`;
   - the `CheckThat integration:` stamp in the addon's `AGENTS.md` (or `CLAUDE.md`) is older than the toolkit's [integration contract](agent-integration.md). It looks in the current folder and its parents up to the one with `.git`, and names each number that is behind. It says nothing when there is no stamp. `ct doctor --tools` prints the same warning. Neither changes the exit code.

3. **Run offline checks and dry-run the flow.**

   ```sh
   ct lines plans/myaddon.yaml --addon-src MyAddon --strict
   ct offline plans/myaddon.yaml --addons . --client both
   ct replay-flow plans/myaddon.yaml
   ```

   Run `ct offline` only on plans that have an `offline:` block.

4. **Compile the plan.**

   ```sh
   ct compile plans/myaddon.yaml -o build/myaddon.ct
   ```

   `ct compile -o` creates any missing parent folders automatically (such as `build/`). Leave `needs` out of your YAML. Compilation stamps the highest required plan revision so an older CheckThat addon refuses the plan before running it. `ct validate` rejects a `needs` value that is too low for the plan's keys or higher than your tools understand.

   - Revision 2 adds `commands`.
   - Revision 3 adds `within` and the `money`, `bag-free-slots`, `item-count` and `frame-text` probes.
   - Revision 4 adds `bind-location`, `in-combat`, `call` on a player-judged step and `capture`.
   - Revision 5 adds one-item action or expect lists, `background`, `suite`, `snapshot` and the `frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line` and `is-secure` probes.
   - Revision 6 adds format `ct: 2` with `visual` declarations. In-game import requires CheckThat 1.6.0 or newer.

5. **Import and run in WoW.** Copy your addon and `CheckThat` into `Interface/AddOns/` and log in. Type `/ct import`, paste the contents of `build/myaddon.ct`, and select **Start run** (or type `/ct start MyAddon`). To try CheckThat by itself before running your own plan, choose **CheckThat self-test (built-in)** in `/ct import`.

6. **Save and collect results.** After finishing the run, type `/reload` (or log out) so WoW saves the run to disk. Then collect and summarize it:

   ```sh
   ct collect --plan plans/myaddon.yaml --dest evidence
   ct report --dest evidence
   ```

   See [Collect evidence](harvesting.md) for reports, diffs, trends, and screenshots, and [Feature reference](features.md#automatic-steps) for automatic step rules.

## Keep a plan short

Reserve in-game plans for what a fake client cannot prove: real game data and events, UI drawing, sound, combat and protected actions, other addons, and saved variables across `/reload`. Move pure logic to `ct test` ([Test your addon's Lua](addon-tests.md)).

- Give each step a complete player-facing flow, not one isolated detail.
- Keep plans to at most 25 steps and sections to at most 10. Before each release, run your short foundation plan rather than every feature plan.
- Measure coverage instead of guessing: map spec requirements to plan steps and unit tests with `ct coverage` ([Check what the plans cover](#check-what-the-plans-cover)).
- Long plans can roll over your addon's debug log cap mid-run—making late absence or exact-count checks unprovable—and can leak state from earlier steps.

## Lists, async steps, and steps for one character

- **Multiple actions.** `action.text` can be a list of 1 to 6 short actions. A one-item list requires plan revision 5. The card renders a checkbox for each item so the tester can tick them off. Ticks are saved on the attempt and unticked items appear in reports, though ticks never record a verdict on their own. Keep `copy-slash` text as a single string.
- **Multiple results (`expect`).** `expect` can be a list of 1 to 6 short expected results, shown as separate lines on the card. A one-item list requires plan revision 5. Items can also be structured `{ text: "...", proof: check|player }` objects so plan authors and reviews explicitly distinguish machine-verified results (`proof: check`) from player-observed ones (`proof: player`); `ct compile` strips `proof` before sending the plan to WoW.
- **Timing, screenshots, review notes, and sharing (`resultPause`, `screenshot`, `reviewer`, `share`, `handoff`).**
  - Top-level `resultPause` (`0` to `3`, default `3`): seconds the card pauses on a CheckThat-recorded result before advancing (`0` advances immediately for long automatic sequences; player-recorded results keep 3 seconds).
  - Step `screenshot: true`: prompts or marks the step as expecting a screenshot collected alongside the run.
  - Step `reviewer: "..."`: reviewer-only verification note preserved verbatim in exports (never shown as a player action).
  - Step or section `share: none | reload | export`: tells the card whether to prompt for `/reload` (to flush saved logs) or open `/ct export` after the step (or after the last step of a section).
  - Top-level `handoff: "..."`: once-per-run wrap-up text shown after the final step.
- **Macros (`macros` and `action.kind: secure-macro`).** Define reusable macro bodies (up to 255 characters each) at the top level and reference them by `id` from a step with `action: { kind: secure-macro, macro: <id> }`. Macro lines follow the same command allow list as `commands:`:

  ```yaml
  macros:
  - id: toggle_panel
    text: |
      /my toggle
      /my status
  # in a step:
  action: { kind: secure-macro, macro: toggle_panel }
  ```
- **Plan version.** Top-level `version` is an author label (such as `"1.2"`) ignored by CheckThat. To verify the loaded addon version in WoW, use a version step checking a `version` fact.
- **Clients.** Set `clients` on a step or section to limit it to one client: `era` or `forever` (or the long forms `classic-era` and `forever-camelot`). `ct compile` writes the long forms automatically.
- **Cleanup.** Set `cleanup` on a step to a short sentence that undoes what the step changed (such as `"Turn the feature back on."`). After the step finishes, the card shows it in amber under the result (`Then: ...`) and at the top of the next step (`First, after the last step: ...`), surviving `/reload`. Use WoW color codes, never Markdown.
- **Watch while the player plays.** Set `auto: true` and `background: true` on an independent step. It watches from run start or category selection, even with a manual card hidden, during a result pause or while the player views an ended run. A new plan on the Start screen leaves these checks running until the player starts another run. Use one fact tied to the event you want. Two separate log lines can come from unrelated actions. Keep calls, setup, reloads and visual decisions on foreground steps. Positive checks pass when evidence appears. Absence checks require `scope: run` and can pass only at run end. A missing positive result ends unverified. If a dependency loads later, an attempt starts on the first poll that sees it. Attempt-scoped logs exclude earlier lines. Use `scope: run` when the event can arrive during loading and the entire run is the correct window. Undo starts a fresh attempt but preserves the run boundary.
- **Checked when the run starts.** Set `async: true` on an `auto` step to evaluate its required checks once when the run starts (or reopens via rerun), against the whole retained log. If it passes, CheckThat records `at: "start"` and skips showing the card. Otherwise the step waits for its normal turn. Use `async: true` only for checks that only the current build can satisfy (such as a `version` fact with `eq` or a state probe), because the retained log can contain lines from earlier sessions. Validation rejects `async: true` with `setup`, `call`, `reload`, or any required check that requires a time window: `absent: true`, a `fact` with `op: missing`, `count.exactly`, or `count.max`.
- **Class or profession steps.** A requirement can specify `class` (tokens such as `MAGE`) or `profession` (localized names) with `unmet: inapplicable`. When another character opens the step, CheckThat marks it inapplicable with the requirement's text and never starts its timer. Without `unmet: inapplicable`, an unmet requirement blocks the step as usual. If WoW cannot report class or professions, the requirement passes.

```yaml
requirements:
  caster:
    text: This step needs a Mage or a Priest.
    class: [MAGE, PRIEST]
    unmet: inapplicable
# in a step:
  requires: [caster]
  action:
    kind: manual
    text:
    - Walk into the dungeon.
    - Wait 10 seconds inside.
    - Walk out again.
  expect:
  - The prompt closes when you enter the dungeon.
  - The prompt appears again outside.
```

`ct replay-flow` feeds an async step's expected lines before the run starts so it passes at start. A replay hooks file can set `unmet = { caster = true }` to exercise the inapplicable branch.

## Foundation and feature plans

Declare why a plan exists with `purpose`. `ct compile` strips `purpose` before sending the plan to WoW.

- **`purpose: foundation`** is your release gate. It answers: *do the core systems everything else depends on work in the real game?*
  - Identify your pillars first—the systems whose failure breaks every feature—and name each by its real-game risk (missing client API, real event never arriving, UI failing to draw, saved data lost across `/reload`).
  - One character runs it: any class, any level, no profession, in one stated location—one run per client. List those assumptions in `preamble`.
  - Move steps needing a specific class, profession, dungeon, fight, or third-party addon into a feature plan, an `offline:` block, or `ct test`. Name what moved and where in `preamble`.
  - Aim for one section per pillar, one or two steps per pillar, and 8 to 12 steps total. At least one step should cross a real game threshold end to end. Avoid steps whose only job is restoring one setting.
- **`purpose: feature`** tests one feature deeply: edge cases, negative cases, both clients, multi-character role sets, combat, or instances. Run it when the feature changes, then retire it or keep it as a regression plan.

Write both kinds in player language: `action.text` states what the player does (keeping commands in `commands` behind **Run**), and `expect` states what appears on screen—never what gets logged.

When a plan sets `purpose`, `ct validate` warns (without failing) about:
- a slash command written inside `action.text` or `expect` (except `copy-slash` text, which is the command itself);
- `"log"`, `"logs"`, `"logged"`, or `"logging"` in `expect` (`"log in"`, `"log out"`, and `"log on"` are allowed);
- a `foundation` plan with more than 12 steps (counting `cases`);
- a non-`copy-slash` `action.text` string or `expect` string with more than one sentence (excluding trailing `Press Pass.` or `The card records the result by itself.` boilerplate, and suppressed by `on purpose` in `notes`)—split into consecutive steps or a 2–6 item list;
- any sentence or list item in `action.text` or `expect` over 25 words;
- a manual step that has required assertions and no `notes` explaining why player judgment is still needed (suggesting `auto: true`);
- a manual step with different verdict prompts in separate `expect` items. The card makes each item a checkbox. Put the decision in one sentence, such as “Press Pass if the entire label is visible.”
- a manual step whose `expect` does not end with a button press (for example `Press Pass.`);
- an `auto: true` absence step (`absent: true` on a log check, or `op: missing` on a fact check) with `timeout` above 60 seconds and no `notes` explaining the wait.

## Plan sets

When a feature plan would exceed 25 steps, split it into a set of plans by area—such as `myaddon.core.yaml`, `myaddon.ui.yaml`, and `myaddon.compat.yaml`—run one after another by the same character.

- Give each plan its own version step, setup step, and final no-Lua-error step (`scope: run` on the quiet `errors` source; see [Unit-test checks](#unit-test-checks)).
- Give each plan its own section and step id ranges so no id appears in two plans.
- Name every partner file in each plan's `preamble`.
- CheckThat stores one active plan per addon and starts runs from the last imported plan. Import, start, and finish one plan before importing the next.

For checks requiring multiple characters (such as bank and alt characters), write one plan per role (`<name>.<role>.yaml`). See [Coding-agent skills](skills.md).

## Test settings

A plan that assumes default settings fails for testers who customized them, and step commands that overwrite settings disrupt the tester's own setup. When a plan depends on specific settings, add a test-settings mode to your addon:

- Provide a toggle command (for example `/my testsettings on` and `off`) that saves the character's real settings and frame positions aside, activates fresh test defaults, and restores the real settings on `off`. Keep the mode active across `/reload` and print a chat notice at login while it is active.
- Before swapping settings, close open dialogs, previews, or pending callbacks, and write one debug log line for the swap rather than one per setting.
- In the plan's setup step, run commands in this order: turn debug logging on, enable `testsettings on`, then `/reload`. Assert the debug-on line, login line, and active test-settings line. Turn debug logging on first so no lines are dropped.
- With `CheckThat.OnRun` ([Make your addon testable](debug-logging.md#react-to-run-start-and-end)), the run start turns test settings on and every run end gives the tester's settings back. Prove the restore with `ct test`; no plan step can see the end of its own run. Without `OnRun`, the plan's final step turns the mode off and asserts the restore line.

Subcommands under your addon's slash prefix require no special configuration—listing `/my` in `commands:` allows `/my testsettings on` and `/my testsettings off`.

## Commands of the addon under test

A plan targets any addon by its folder name (`addon: MyAddon`). Step commands, copy boxes, and macros may use shared commands (`/reload`, `/reloadui`, `/console scriptErrors 0|1`) plus the addon's own slash prefixes listed in `commands:`:

```yaml
addon: MyAddon
commands: [/my, /myaddon]
```

- Each prefix is one word after `/`, up to 8 prefixes. Listing `/my` allows `/my` and any subcommand like `/my debug on`.
- `ct validate` and in-game import always reject `/run`, `/script`, `/dump`, `/console` (except `scriptErrors 0|1`), game debug tools (`/fstack`, `/etrace`, `/tinspect`, `/api`), `/macro`, `/logout`, `/quit`, and `/camp`. Plans for other addons also cannot list or use slash commands reserved for CheckThat or its built-in addon profiles. Any step command whose prefix is not listed fails `ct validate` with `list its prefix in commands`.
- In game, CheckThat offers a listed prefix as a **Run** button or in the `CT` macro only when WoW confirms your addon registered that `SLASH_<NAME>1` global, or when your addon declares its prefixes with `CheckThat.Commands("MyAddon", { "/my", "/myaddon" })` ([Make your addon testable](debug-logging.md#declare-slash-commands)). Commands owned by another addon or by Blizzard are never offered as buttons, though the tester can still type them.
- A **Run** button holds up to four command lines and 255 characters with the line breaks. `ct validate` warns about a step with more. Split the step, or write `copy only` in its `notes` when the player copies the commands.
- The start screen lists which commands are offered and which are not, and `/ct log` prints `plan commands offered: ...; not offered: ...`.
- `commands:` requires plan revision 2; `ct compile` writes `needs: 2` automatically.

## Declare rendered checks

Use `ct: 2` at the root of a plan that requires browser observations. Compilation writes `needs: 6` when omitted. Import requires CheckThat 1.6.0 or newer. Existing `ct: 1` plans retain their format through reader revision 5. Format 2 requires one `visual` declaration on every expanded card, including case expansions. The in-game action and expected result still apply.

Choose an existing card and Lua test that checks its resulting UI state. Copy the plan and its sibling review to a new filename, change the root `ct` value to 2 and add `visual` on every card. For example, [RowCheck's rendered plan](../examples/RowCheck/plans/rendered.yaml) adds this declaration to its existing `row.restore` card:

```yaml
visual:
  target: SelectedLabel
  at: after
  checks:
    - {id: SelectionText, kind: text, equals: Row 12 (selected)}
    - {id: SelectionFits, kind: fits}
    - {id: SelectionPainted, kind: painted}
```

Keep the card's action, expected result, assertions and player verdict. Classify the other cards, for example:

```yaml
visual: {exclude: native-only}
```

The sibling `rendered.review.json` retains review format 1. Its `cards` entry names the tested scenario and exact assertion label. For RowCheck this entry also identifies the prerequisite and the in-game observation:

```json
"row.restore": {
  "place": "here",
  "window": "rows",
  "scenario": "row.restore",
  "check": "selection facts",
  "after": ["row.saved"],
  "live": "Confirm the selected label is visible and fits in the game."
}
```

Retain the rest of the [review file](../examples/RowCheck/plans/rendered.review.json) when adapting an existing plan. Bind the alias at the [Lua checkpoint](visual-setup.md#verify-rendered-plan-cards). For a before-action input check, see `row.select` in the same example.

- Use exactly one form of `visual`. Exclusions are `nonvisual` for a card without a visual requirement and `native-only` for a result that requires the game.
- Name the target alias, the checkpoint (`before` or `after`) and 1–16 required checks. The default subject is `self`. Use `subject: uniqueTextChild` when the bound frame has exactly one text child.
- IDs start with an ASCII letter and contain up to 64 ASCII letters, digits, underscores or hyphens. Check IDs and the optional input ID must be unique within a card.
- `text` checks the exact displayed string and fails if the browser clips it. Limit `equals` to 1–256 UTF-8 bytes. `centered` checks the content center against the bound frame, with integer `withinPixels` from 0 to 32. `fits` checks for clipping and overflow, including fractional horizontal clipping that can trigger an ellipsis. `painted` checks for a visible contribution to the browser image. A partly clipped label can still contribute pixels. Add `fits` to require the entire label. `receivesPointer` checks the actual browser hit at the subject center.
- The optional `input` requires `at: before` on the visual declaration, subject `self` and a `receivesPointer` check. Only a single center click with exactly one callback is supported.

Choose expected text and tolerances from the feature requirement and relevant [measured client contracts](contracts.md). Record the matching native screen when existing evidence is insufficient. For centering, `withinPixels` is the permitted error relative to the bound frame. Choose the tolerance before judging a failed screenshot. Use [rendered plan checkpoints](visual-setup.md#verify-rendered-plan-cards) and run `ct check-plan --visual` against the exact compiled import. Each client's browser report must cover every required check. Continue to record actual in-game results for native layout, input authorization, server responses and player judgments.

## Replay a plan

Before handing off a new or revised plan, [check the exact import against the addon](verification.md#check-a-plan-before-handoff) with `ct check-plan`. Map each card to an observed effect. Keep the foundation repeatable, group independent actions by location and explain any required return trip.

Before sending a plan to a tester, dry-run its step flow in the fake client (needs LuaJIT):

```sh
ct replay-flow plans/myaddon.yaml
ct replay-flow plans/myaddon.yaml --hooks plans/myaddon_hooks.lua
```

`ct replay-flow` starts a run on both Classic Era and WoW Forever and walks through every step: it injects the log lines and facts each step checks, lets automatic steps settle, and clicks Pass on manual steps. It fails (exit `1`) if:

- a step asserts the line its own result press writes (`[ct] step <id> ...`), which leaves the step unverified and stuck;
- an automatic step never settles, or a step ends with no result;
- a step loops endlessly or is never reached on either client;
- a plan declares `purpose` and a manual step has no `notes` while all its required assertions already pass before the button press (make it `auto: true` or explain in `notes` why the player must judge it).

It prints a warning when the card visits a step a second time so you can confirm the step text makes sense on both visits. If a plan has steps that intentionally click Undo, Fail, jump categories, or revisit a step, pass `--hooks <file>.lua` returning a table with optional fields:

- `verdict[stepId] = "partial" | "fail" | "skip"` — press a non-default verdict on that step (default `"pass"`).
- `revisits[stepId] = true` — allow the card to visit that step more than once without warning.
- `unmet[reqId] = true` — simulate an unmet `inapplicable` requirement at run start so that branch is exercised.
- `action[stepId] = function(R) ... end` — run custom Lua instead of default evidence injection, using `R.App`, `R.ns`, `R.step`, `R.feed(step)`, and `R.press(verdict)`.

Because `ct replay-flow` synthesizes expected log lines itself (`evidence assumed`), it proves step flow—not that your addon actually writes those lines. It warns `evidence not derived` for checks it cannot synthesize (such as a pattern with a back-reference).

It warns `fragile log window` for a step whose absence or upper-count check (`absent`, `count.max`, `count.exactly`) reads a log with a `cap` when the step's window was not exact, or was exact only because the log held fewer lines than its cap with less than a margin to spare. The margin is a tenth of the cap and at least 10 lines. In the game your addon writes more lines than the replay does, so such a check can turn unverified there: raise the log's cap, give the step's window a distinctive line before the action, or log entries with changing times. The warning does not change the exit code.

To verify that your addon's Lua source actually contains every asserted log line and fact key, run:

```sh
ct lines plans/myaddon.yaml --addon-src MyAddon --strict
```

`ct lines` matches literal strings, tagged lines, runtime-concatenated lines (longest literal run of 8+ characters), and `string.format` strings across placeholders, across `equals`, `contains`, and plain parts of `pattern`. A format string proves a line in one of two ways:

- At least 8 characters, and half the line, come from the format string's own text.
- Every character is proven: at least 3 come from the format string's own text, and each `%s` or `%q` prints a whole string quoted in the same file. `Log("popup: %s", kind)` with `answer("cancel")` in that file proves `popup: cancel`. A value from another file, a number, `tostring(...)` or a trailing comment proves nothing, and neither does a line made from a format such as `"%s %s"`.

`ct lines` cannot tell which value reaches which placeholder, so a quoted value proves any `%s` of its file. Without `--strict`, it prints missing lines and exits `0`; with `--strict`, any miss exits `1`.

A pattern is found by its longest literal run. When it has more runs, such as `items: vendor ` and ` -> flagged` in `^items: vendor .* %-> flagged$`, `ct lines` also looks for one source line that holds them all in order. A format conversion on that line can stand for the pattern's wildcards, and a leading `[tag]` can be a quoted tag in that file. A pattern that fails this second test prints as `partly found` and still counts as found. Add `--all-runs` to count it as not found. A message built over several source lines or from a value in another file is `partly found` even when the addon writes it, so check such a line by hand. Lua patterns have no alternation: `^popup: (cancel|allow)$` matches only the text `popup: cancel|allow`, and `ct lines` says so when it misses one. Write one check for each choice.

Assert a line from its start, not a fragment of its end. `pattern: '^items: vendor .* %-> flagged$'` matches only the line you mean; `contains: '-> flagged'` also matches any other line that ends that way, such as a debug probe's.

## Check a plan against saved variables

Judge a plan's log and fact checks against saved variables without opening WoW (needs LuaJIT):

```sh
ct replay plans/myaddon.yaml --sv fixtures/myaddon-sv
ct replay plans/myaddon.yaml --run <run-id> --dest evidence
```

- **`--sv <dir>`** reads SavedVariables `*.lua` files from a fixture folder (anonymized, with an optional `fixture.json` containing `{"recorded": "YYYY-MM-DD", "digest": "<plan digest>"}`). It warns if `fixture.json` is missing or its digest differs from the plan.
- **`--run <run-id> --dest evidence`** replays directly against the `CheckThat.lua` and addon saved-variable copies collected with that run (account-wide files plus that run's character files only), printing each file used. Use this after revising a plan before asking for a new in-game run.

Notes on `ct replay`:
- It prints JUnit XML (or writes it with `-o <file>`) and exits `1` if any required check fails.
- Every check reads the whole log (like `scope: session`). Typos in `contains` or `pattern`, missing lines, and forbidden lines present in the log all fail.
- Window-dependent checks (`absent`, `exactly`, `max`, `missing` fact) that are not contradicted by the whole log, plus game `state` probes, are reported as `not judged offline`. Diagnostic assertions are skipped.
- A saved-variables file first collected after the run produces a warning because it may include later lines.

### Reproduce a failed numeric fact

Choose a non-sensitive measurement such as a scroll offset. With the original plan and the exact ID of a finished run, replay just that assertion and save a small fixture in a new folder.

```sh
ct replay examples/RowCheck/plans/row.yaml --run <run-id> --dest evidence --expect-version 0.1.0 --fact row.restore offset --save-fixture build/row-offset
ct replay examples/RowCheck/plans/row.yaml --sv build/row-offset --fact row.restore offset
```

Both commands exit 1 when they reproduce the failure. Use `-o` for a separate JUnit report. Exit 2 means the tool could not establish the case. Omit `--save-fixture` for a one-time comparison. The tool reads the last attempt of the latest collected revision. It checks the addon, target version, plan digest and client build. If the export records a step order, the step must appear exactly once. Its saved category and selection must agree with the plan when present. Earlier exports can omit these fields. An attempt that opened and finished on different builds cannot supply a fixture. A matching failure must include one intact numeric hit for the selected key. A player judgment alone cannot supply one.

Use a single required last-value comparison on `CheckThatDB.global.facts` with a strings log. Supported operators are `eq`, `ne`, `lt`, `le`, `gt`, `ge`, `between` and `approx`. Counts and references to captured values need more context. The fixture holds the plan digest and one reconstructed fact with its addon, key and numeric value. Review the value for sensitive information before sharing it. Keep raw saved variables private.

The fixture tests the rule against the recorded value. To check an addon fix, exercise the corresponding callback in an addon test and check its new output. Keep visual checks for clipping and other rendering results.

## Check addon code offline

A plan can include a top-level `offline:` block that loads your addon's TOC files in the fake WoW client (`ct offline`), runs scripted steps or Lua hooks, and replays recorded Blizzard API answers from CTProbe (`ct recordings`). `ct compile` strips `offline:` before sending the plan to WoW.

See [Offline plan checks and recordings](offline-and-recordings.md) for the full guide:

- [Check addon code offline](offline-and-recordings.md#check-addon-code-offline) — `tocs`, `level: 11` (or `level: 9`), `mocks`, `groups`, `reload`, `uncachedItems`, `character`, and `perCharacter`
- [Lua hooks](offline-and-recordings.md#lua-hooks) — `hooks:` files and `ctx` helpers
- [Record your own calls](offline-and-recordings.md#record-what-your-addon-needs) — capturing real WoW API answers with CTProbe
- [Offline block reference](offline-and-recordings.md#offline-block-reference) and [Older offline levels](offline-and-recordings.md#older-offline-levels)

For standalone Lua unit tests outside a plan YAML, use `ct test` ([Test your addon's Lua](addon-tests.md)).

## Call an entry from a step

A step can call a function your addon registered with `CheckThat.Entry` ([Make your addon testable](debug-logging.md#expose-entry-points)) and check the resulting fact line:

```yaml
- id: my.add
  title: Add two numbers
  auto: true
  action: { kind: manual, text: CheckThat calls the entry. }
  expect: The step passes automatically.
  verify: [assertions]
  call: { addon: MyAddon, entry: add, args: [2, 3] }
  assertions:
  - { kind: log, source: facts, equals: '[MyAddon] entry.add=5' }
```

The plan must define the `facts` log source. The same entry can be called offline in an `offline:` block.

A step the player judges can call an entry too. The entry runs when the step opens, and the card shows its check as met before the player decides. The player's Pass is judged with the fact and the step's other checks, so a wrong answer turns Pass into Fail:

```yaml
- id: my.window
  title: The status window shows the low bag space row
  action: { kind: manual, text: Open the status window. }
  expect: The window shows the row. Select Pass.
  verify: [player, assertions]
  call: { addon: MyAddon, entry: window }
  assertions:
  - { kind: fact, source: facts, addon: MyAddon, key: entry.window, op: contains, value: bagspace }
```

- A call that opens in combat is refused, and CheckThat calls again in the same attempt once combat ends.
- A call on a step that is not `auto` requires plan revision 4; `ct compile` writes `needs: 4` automatically.

### Run a batch of entries (`suite`, revision 5)

To run up to 20 `CheckThat.Entry` callbacks in sequence across frames (pausing cleanly if combat begins) with optional per-item cleanup, use `suite:` (requires plan revision 5 and `CheckThat.API_VERSION` 5):

```yaml
- id: my.suite
  title: Run integration entry suite
  auto: true
  action: { kind: manual, text: CheckThat runs the suite entries. }
  expect: Every suite entry passes.
  verify: [assertions]
  suite:
  - { addon: MyAddon, entry: setup_filter, args: ["junk"], teardown: reset_filter }
  - { addon: MyAddon, entry: verify_filter }
  assertions:
  - { kind: fact, source: facts, addon: MyAddon, key: entry.verify_filter, op: eq, value: true }
```

## Carry a value to a later step

A `log` check with a `pattern` can keep the value it matched with `capture: <name>`. A later step's check reads it as `{name}`:

```yaml
# step 1.3
assertions:
- kind: log
  source: debug
  pattern: '^vendor learned: .- %(npc (%d+)%)'
  capture: npc
# step 6.2, after /reload
assertions:
- kind: log
  source: debug
  contains: 'vendor kept: npc {npc}'
```

Good to know:
- The value is the first capture of the pattern on the last matching line, or the whole match when the pattern has no capture. It is kept only when the check passes in a recorded result.
- `{name}` works in `equals`, `contains`, `pattern` (the value is escaped) and `value`. A filled `value` compares as the type of what the check reads: a number for a number fact or global, `true`/`false` for a boolean, and text for `contains`, `matches`, `frame-text`, `bind-location` and text globals.
- A pattern (or `matches` value) that reads `{name}` must stay within 200 characters with each value at its longest (80 characters, 160 once escaped). Validation refuses a longer one; use `contains` or `equals` instead.
- Only names the plan captures are placeholders; other `{text}` stays literal. A name is captured once in a plan, and only a later step may read it.
- `capture` needs a `log` check with `pattern`, without `absent` or `count`. Names are a letter followed by letters, digits or `_`, at most 32 characters.
- The value belongs to the run and survives `/reload`. Only a capturing step with a pass or partial result gives it: Undo, a rerun or a Redo that does not pass takes it back. A check whose value is missing is unverified, never a pass.
- `ct replay-flow` writes the filled line, `ct replay` carries the value from step to step, and `ct lines` looks for the literal part of a line that holds `{name}`.
- `capture` requires plan revision 4; `ct compile` writes `needs: 4` automatically.

## Check what the plans cover

```sh
ct coverage plans/myaddon.yaml --addon-src MyAddon [--specs <dir>] [--tests <dir>] [--harness] [--evidence [--dest evidence]] [--format md|json]
```

Pass one or more plan files for the same addon (the addon's slash prefixes must be listed in `commands:` unless CheckThat already knows them). `ct coverage` scans your addon's Lua source—so refactoring how commands or settings are declared can change what it finds—and reports which slash subcommands, setting keys, and spec requirements are covered by plan steps or left unused:

- **Subcommands** are extracted from `cmd == "name"` checks in `Slash*.lua` files and every Lua file your TOC lists (following `.xml` includes, skipping `Libs/`). The scanner also reads literal comparisons with the first argument of inline `SlashCmdList` handlers. For example, `msg == "gaps watch"` adds `gaps`. A pattern match alone does not establish a command. A step covers a subcommand when its action text, `commands`, macro, `setup`, or `cleanup` mentions `/<prefix> <name>`. Addons that dispatch `SlashCmdList` another way are not extracted automatically, and finding no subcommands fails `ct coverage` with an error.
- **Settings (source scan)** are extracted from AceConfig option tables (`key = { type = "toggle", ... }` or helper calls like `add(group, "key", { type = "toggle", ... })`) and dotted keys in `Settings*.lua` tables (`["a.b"] = {`), skipping `Libs/` and `Locales/`. A step covers a setting when a slash command, fact key (or its trailing dotted parts), or state probe (`name` or `path`) names it.
- **Settings (`--harness`, needs LuaJIT)** loads your addon's TOC in the fake client (running your addon's Lua, so use only addons you trust) and reads every value-holding AceConfigRegistry-3.0 option (`toggle`, `range`, `select`, `multiselect`, `input`, `color`, `keybinding`) keyed by setting name alone, so two settings with the same key in different groups count once. Results are merged with the source scan; the report prints `settings read from: registry (N tables, X.toc) and the source`, or `source (<reason>)` if the registry is empty or loading fails. It prefers `*_Vanilla.toc` (else the first TOC) and stops after 60 seconds.
- **Requirements** come from `### Requirement:` headings in `openspec/specs/*/spec.md` next to your addon folder (or `--specs`). Declare coverage on sections or steps with `covers:`:

  ```yaml
  sections:
  - id: bags
    covers: [Bag updates are counted]
    steps:
    - id: bags.count
      covers: [Bag count survives reload]
  ```

  `ct validate` checks every `covers:` name against your specs, and `ct compile` strips `covers:` before encoding.
- **Unit tests** also count toward spec requirements: add `-- covers: <Requirement name>` comments above tests in your `tests/*.lua` files (next to the addon folder, or `--tests`; folders named `fixtures` are skipped). A trailing ` -- note` is ignored.
- **Live results (`--evidence`)** joins the newest finished collected run of each plan, marking each covered item `passed`, `failed` (failed or unverified), or `never-run` (for plan steps only, not unit tests).

## Good logs make good plans

A step can only verify itself automatically when your addon writes a clear log line or reports a fact. See [Make your addon testable](debug-logging.md).

Because a plan can read globals listed in `logs:` or `global-value` checks, the start screen lists every global the plan reads before a tester begins. Name only the globals your plan needs.

## Time between two lines

A `log-sequence` check verifies that lines appeared in order. Any item after the first can add `within` (whole seconds from `1` to `600`) to require it to appear within that many seconds of the previous item:

```yaml
logs:
  debug: { global: MyAddonDB, path: global.log.entries, format: entries, cap: 300 }
# in a step:
  assertions:
  - kind: log-sequence
    source: debug
    sequence:
    - contains: "[merchant] sell started"
    - { contains: "[merchant] sell done", within: 2 }
```

- `within` is rejected on the first sequence item because there is no earlier line.
- The log source must store timestamps (`format: entries`, where each entry is `{ t = <seconds>, msg = "<line>" }`).
- A line that arrived late, never arrived, or came from a log without timestamps leaves the check `unverified` (`sequence stopped at item N`), never `fail`.
- `within` requires plan revision 3; `ct compile` writes `needs: 3` automatically.

## Read the game state

A `state` check reads a live value from WoW and compares it using fact operators. Probes are read-only and work in combat.

| Probe | Reads |
| --- | --- |
| `addon-loaded` | Whether an addon is loaded, by folder name (`name`). |
| `global-value` | A global (`name`), or a dotted field inside a table global (`path`). |
| `frame-shown` | Whether a named frame is visible (`name`). |
| `money` | The player's money in copper. |
| `bag-free-slots` | Free slots across bags 0–4 summed, or one bag with `bag: 0..4`. |
| `item-count` | Count of an item in bags by item `id`. |
| `frame-text` | Text of a named frame (`name`), truncated to 80 characters. |
| `bind-location` | The place your Hearthstone is bound to, as text, truncated to 80 characters. |
| `in-combat` | Whether you are in combat: `true` or `false`. |
| `frame-rect` | Effective-scaled bounding box of a visible named frame (`name`), formatted `"left,bottom,width,height"` (`%.1f`). (rev 5) |
| `frame-overlap` | Whether two visible named frames (`name` and `other`) overlap: `true` or `false` (`false` if either is hidden). (rev 5) |
| `frame-alpha` | Effective alpha (falling back to alpha) of a named frame (`name`), as a number. (rev 5) |
| `frame-strata` | Frame strata string (`GetFrameStrata()`) of a named frame (`name`), such as `"DIALOG"`. (rev 5) |
| `frame-texture` | Texture path or file ID string (`GetTexture()`) of `name`, `name.texture`, or `name.icon`. (rev 5) |
| `frame-enabled` | Whether a named control (`name`) is enabled (`IsEnabled()`): `true` or `false`. (rev 5) |
| `cvar-value` | Current string value of a CVar (`name`), truncated to 80 characters. (rev 5) |
| `tooltip-line` | Left text of line `line` on tooltip `name` (defaults to `GameTooltip`), or all non-empty left lines joined by `\n` (up to 30) when `line` is omitted. (rev 5) |
| `is-secure` | Whether global `name` (or table field `_G[name][key]` when `key` is set) is secure via `issecurevariable`: `true` or `false`. (rev 5) |

```yaml
assertions:
- kind: state
  probe: money
  op: ge
  value: 100
- kind: state
  probe: bag-free-slots
  bag: 0
  op: ge
  value: 5
- kind: state
  probe: item-count
  id: 6948
  op: ge
  value: 1
- kind: state
  probe: frame-text
  name: MyAddonFrame
  op: contains
  value: Ready
```

Good to know:
- Missing or hidden (secret) values read as unknown and leave the check `unverified`, never `0` or `false`.
- `bag` accepts `0` (backpack) through `4`; bank bags are excluded. `item-count` counts bag items only.
- On Era, `bag-free-slots` includes specialized bags (quivers, ammo pouches, soul bags).
- Failed `money` checks never save the observed copper amount in results.
- `frame-text` frames are listed on the start screen alongside globals because their text can appear in results.
- `money`, `bag-free-slots`, `item-count`, and `frame-text` require plan revision 3 (`needs: 3`); `bind-location` and `in-combat` require revision 4 (`needs: 4`).
- Plan revision 5 adds the nine read-only probes listed above (`frame-rect` through `is-secure`) and `kind: snapshot` assertions, which read ephemeral tables published by `CheckThat.Snapshot(addon, key, table)` without storing raw tables in SavedVariables ([Public API](agent-integration.md#public-api)):

  ```yaml
  assertions:
  - kind: snapshot
    addon: MyAddon
    key: panelState
    path: rows.count
    op: ge
    value: 1
  ```

- `in-combat` answers unknown, never `false`, when the game cannot say. Use it to prove a step ran in or out of combat.

## Categories

```yaml
categories:
- id: bank
  title: Bank
- id: mail
  title: Mail
sections:
- id: s1
  title: Bank steps
  category: bank
  steps:
  - id: bank.open
    category: mail
```

Without `categories:`, each section acts as its own category. With `categories:`, every step must belong to one (directly or via its section). Both categories and sections accept an optional `intro` sentence. Category ids use lowercase letters, digits, `.`, `_`, or `-`, must not collide with any step id, and must not be `failed` (reserved for `/ct rerun failed`).

## Unit-test checks

Use `assertions` to check typed fact values, counts, and quiet error logs ([Feature reference](features.md#unit-test-checks)):

```yaml
logs:
  facts: { global: CheckThatDB, path: global.facts, format: strings, cap: 300 }
  errors: { global: CheckThatDB, path: global.errors, format: strings, quiet: true, cap: 100 }
  blocked: { global: CheckThatDB, path: global.blocked, format: strings, quiet: true, cap: 50 }
# in a step:
  assertions:
  - kind: fact
    source: facts
    addon: MyAddon
    key: freeSlots
    op: between
    value: [1, 5]
  - kind: fact
    source: facts
    addon: MyAddon
    key: ratio
    op: approx
    value: 0.5
    tolerance: 0.01
  - kind: fact
    source: facts
    addon: MyAddon
    key: sold
    op: exists
    which: any
    count: { min: 2 }
  - kind: log
    source: errors
    pattern: "%[MyAddon%]"
    absent: true
```

Each line in `CheckThatDB.global.errors` carries the addon name from its file path (`<time>.<n> [MyAddon] <message>`, or `[?]` if no path is present). Use `pattern: .` with `absent: true` to require zero errors from any addon, or `pattern: "%[MyAddon%]"` to scope to your own addon.

- **Fact matching mode (`which`) and diagnostic checks (`diagnostic`).** A `kind: fact` assertion accepts `which: last` (default — judges the most recent matching fact in scope), `which: any` (passes if any matching fact satisfies `op`), or `which: all` (requires every matching fact in scope to satisfy `op`). Add `diagnostic: true` to any assertion to record its outcome for reviewers without letting it fail or block the step verdict.
- **Lua patterns.** A `pattern` (or `matches` value) can be up to 200 characters. `ct validate`, `ct compile`, and `/ct import` reject syntactically invalid Lua patterns (unclosed `(` or `[`, trailing `%`, invalid back-reference, NUL byte). Simple patterns use WoW's `string.find`; complex patterns run under a step budget so a pathological line cannot freeze the client and instead leaves the check `unverified`.
- **No `null` values.** Text, list items, and `value` cannot be YAML `null`; `ct validate` reports the exact path.
- **Compiled size limit.** `ct compile` fails if the encoded string exceeds 120,000 characters.
- **Parameterized steps (`cases`).** Expand one step template across a list of values (`{{var}}`), producing step ids `<id>.<case>`:

  ```yaml
  - id: bind
    title: Bind a {{slot}} item
    expect: Chat says the {{slot}} item is bound.
    cases:
    - { id: cloth, vars: { slot: cloth } }
    - { id: mail, vars: { slot: mail } }
  ```

- **In-game self-test command.** Add a slash command (such as `/my selftest`) that runs live checks and reports facts, then trigger it from an `auto: true` step with **Run**.

## Facts from the addon under test

When a result is a value or has no debug log line, report it with `CheckThat.Report("MyAddon", "bagFull", true)` ([Make your addon testable](debug-logging.md#publish-a-fact)). Add CheckThat's facts list under `logs:` and assert with `kind: fact` (recommended for typed comparisons) or `kind: log`:

```yaml
logs:
  facts:
    global: CheckThatDB
    path: global.facts
    format: strings
    cap: 300
# in a step:
  assertions:
  - kind: log
    source: facts
    equals: '[MyAddon] bagFull=true'
```

With `auto: true`, the step passes automatically when your addon reports the fact after the step opens.
