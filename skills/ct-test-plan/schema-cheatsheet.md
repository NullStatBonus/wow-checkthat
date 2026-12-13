# Plan YAML cheatsheet

Concise field reference for CheckThat plan YAML (`ct: 1`). Read `$CT/schema/test-plan.schema.json` only when you need an uncommon field.

## Top-level keys

```yaml
ct: 1
kind: plan
purpose: feature        # foundation | feature (required on every new plan)
addon: MyAddon          # folder name of the addon under test
title: Short plan title
preamble: |-            # native color codes only; no Markdown
  Play any character, out of combat.
handoff: "Type |cff99ccff/reload|r so the game saves the run."   # optional
commands: [/my]         # slash prefixes for addons not built into CheckThat
categories:
  - id: core
    title: Core checks
logs:
  debug:
    global: MyAddonDB
    path: log.entries
    format: entries     # entries | strings
    cap: 300            # known log bound, if any
  facts:
    global: CheckThatDB
    path: global.facts
    format: strings
    cap: 100
  errors:
    global: CheckThatDB
    path: global.errors
    format: strings
    quiet: true
    cap: 100
requirements:
  loaded:
    text: MyAddon is loaded
    probe: addon-loaded
    name: MyAddon
  mage_only:
    text: A Mage character
    class: [MAGE]       # or profession: [Engineering]
    unmet: inapplicable # step becomes inapplicable instead of failing
macros:
  - id: pair
    text: |-
      /my debug on
      /my status
sections:
  - id: s1
    title: Section title
    category: core      # optional; inherited by steps
    requires: [loaded]  # optional; inherited by steps
    setup: Optional shared setup
    clients: [classic-era] # omit when shared by both clients
    steps: []
offline: {}             # optional; see offline.md
```

## Step fields

```yaml
- id: my.s1.1           # stable key; never renumber or rename once created
  title: Short step title
  category: core        # optional
  clients: [forever-camelot] # omit when shared
  setup: Short setup.   # optional
  cleanup: Short cleanup. # optional; native color codes only
  reload: true          # optional; step expects /reload
  action:
    kind: manual        # manual | copy-slash | secure-macro | wait-event
    text: Press Run to start. # string (1 action) OR 2-6 item list (checkboxes)
    commands: [/my test] # up to 4 lines; omit /script, /run, /dump
    macro: pair         # for secure-macro
  expect: Chat shows the status. The card records the result by itself.
                        # string (1 result) OR 2-6 item list
  verify: [assertions]  # [assertions] for auto; [player] or [player, assertions] for manual
  auto: true            # default when unconditional assertions settle the step
  # async: true         # alternative to background on auto, checked once against retained log
                        # (no setup, no call, no reload, no absence check)
  background: true      # optional on auto (Plan.REV 5): armed at start, settles on any tick
                        # without stopping the card (absence checks require scope: run)
  suite: []             # optional (API 5): 1-20 combat-aware CheckThat.Entry calls
  timeout: 120          # auto steps: 5-300s (default 120; <=60s for absence checks)
  assertions: []
  covers: [Requirement heading] # optional spec heading for ct.py coverage
  notes: Optional reviewer/author note.
  reviewer: Optional cross-character comparison note (for role sets).
```

## Assertion kinds

- **`log`**: `source`, `contains` | `equals` | `pattern` (Lua pattern, <=200 chars), optional `absent: true`, `capture: <name>` (referenced as `{name}` in later steps), `scope: attempt | session | run` (default `attempt`), `diagnostic: true`, `label`.
- **`fact`**: `source: facts`, `addon`, `key`, `op: eq | ne | ge | gt | le | lt | between | approx | type | in | missing`, `value`, `scope`, `label`.
- **`count`**: `source`, `contains` | `equals` | `pattern`, `min` | `max` | `exactly`, `scope`, `label`.
- **`log-sequence`**: `source`, ordered `items` (with optional `within` seconds), `scope`, `label`.
- **`state`**: read-only game probe (`addon-loaded`, `global-value`, `frame-shown`, `money`, `bag-free-slots`, `item-count`, `frame-text`, `bind-location`, `in-combat`, plus Plan.REV 5: `frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, `is-secure`), `op`, `value`, `label`.
- **`snapshot`**: evaluates a bounded ephemeral table published by `CheckThat.Snapshot(addon, key, tbl)` (`addon`, `key`, `path`, `op`, `value`, `label`).
- **`call`**: calls a `CheckThat.Entry` function (`addon`, `entry`, `args`, `op`, `value`, `label`). Works on auto and manual steps.

## Hard rules (enforced by `ct.py validate`)

- Never assert a step's own result line (`[ct] step <its id> ...`). Check it on a later step with `scope: run`.
- Never use Markdown (backticks or `**`) in player text, `preamble`, `setup`, `cleanup`, or `expect`. Use native color codes (`|cffffd100Pass|r`).
- Never cite a step number or step ID in `action.text`, `setup`, or `expect`. Name what the player did instead.
- Never put slash commands in `action.text` (except `copy-slash`) or `expect`. Keep commands in `action.commands`.
- Never mention logs in `expect` (`"log in"` / `"log out"` / `"log on"` are fine).
- `wait-event` is valid only on `auto: true` steps.
- `absent`, `missing`, `count.max`, and `count.exactly` on an `auto: true` step require `timeout`.
- No YAML `null` values and no empty required strings.
