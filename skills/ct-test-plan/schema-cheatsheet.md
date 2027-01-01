# Plan YAML cheatsheet

Concise field reference for CheckThat plan YAML (`ct: 1` or `ct: 2`). Read `$CT/schema/test-plan.schema.json` or `$CT/schema/test-plan-v2.schema.json` for uncommon fields. Format 2 requires CheckThat 1.6.0 or newer (`plan_revision: 6`). Leave `needs` out of source YAML; compilation writes the required revision automatically.

## Top-level keys

```yaml
ct: 1                  # use 2 for a plan with rendered checks
kind: plan
purpose: feature        # foundation | feature (required on every new plan)
addon: MyAddon          # folder name of the addon under test
title: Short plan title
preamble: |-            # native color codes only; no Markdown
  Play any character, out of combat.
handoff: "Type |cff99ccff/reload|r so the game saves the run."   # optional
share: "Optional extra instructions shown on the finished export card." # optional
resultPause: 0          # optional, 0 to 3 seconds after an automatic result; use 0 for many auto steps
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
    cap: 300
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
    clients: [classic-era] # or [era] / [forever] / [forever-camelot]; omit when shared
    steps: []
offline: {}             # optional; see offline.md
```

## Step fields

```yaml
- id: my.s1.1           # stable key; never renumber or rename once created
  title: Short step title
  category: core        # optional
  clients: [forever-camelot] # classic-era (era) | forever-camelot (forever); omit when shared
  setup: Short setup.   # optional
  cleanup: Short cleanup. # optional; native color codes only
  # screenshot: true    # optional: asks tester to press Print Screen (ct collect matches by time)
  # reload: after_action # optional; use with a reload action
  action:
    kind: manual        # manual | copy-slash | secure-macro | reload | wait-event
    text: Press Run to start. # string or 1-6 item checklist (manual)
    commands: [/my test] # up to 4 lines; omit /script, /run, /dump
    # macro: pair       # for secure-macro
  expect: Chat shows the status. The card records the result by itself.
                        # string, 1-6 item list, or { text: ..., proof: ... }
  verify: [assertions]  # [assertions] for auto; [player] or [player, assertions] for manual
  auto: true            # set when required assertions settle the step
  # async: true         # alternative to background on auto, checked once against retained log
                        # (no setup, no call, no reload, no absence check)
  # background: true    # optional on auto (revision 5): armed at start, settles on any tick
                        # without stopping the card (no setup, call or reload;
                        # absence checks require scope: run)
  # call: { addon: MyAddon, entry: status, args: [] } # optional; assert on facts
  # suite:              # optional (revision 5): ordered batch of 1-20 Entry calls (list or object)
  #   calls: [{ addon: MyAddon, entry: status, args: [] }]
  #   teardown: [{ addon: MyAddon, entry: cleanup }]
  # cases:              # optional: expands one template step into <id>.<case.id> cards using {key}
  #   - { id: first, label: First }
  timeout: 120          # auto steps: 5-300s (default 120; <=60s for absence checks)
  assertions:
    - { kind: log, source: debug, contains: status ready }
  # covers: [Requirement heading] # optional spec heading for ct.py coverage
  notes: Optional reviewer/author note.
  # reviewer: Optional cross-character comparison note (for role sets).
```

For a reload step use `action: { kind: reload, text: Press Run to reload the game. }` and `reload: after_action`. Add assertions that prove the result after reload.

## Rendered checks (ct: 2)

Add one `visual` declaration to every expanded step, including `cases` expansions:

```yaml
visual:
  target: StatusLabel   # visual target ID
  at: after             # before | after
  checks:
    - { id: StatusText, kind: text, equals: Ready }
    - { id: StatusFits, kind: fits }
    - { id: StatusPainted, kind: painted }
```

Other check kinds are `centered` (`withinPixels: 0..32`) and `receivesPointer`. To check a button's click, use `at: before`, a `receivesPointer` check, and `input: { id: StatusClick, kind: click, at: center, callbacks: 1 }`. Optional `subject` is `self` or `uniqueTextChild`; clicks require `self` (the default). For cards without a rendered check, use `visual: { exclude: nonvisual }` or `visual: { exclude: native-only }`. Keep the in-game action and expected result. See "Declare rendered checks" in `$CT/docs/authoring-plans.md`.

## Assertion kinds

- **`log`**: `source`, `contains` | `equals` | `pattern` (Lua pattern, <=200 chars), optional `absent: true`, `capture: <name>` (referenced as `{name}` in later steps), `scope: attempt | session | run` (default `attempt`), `diagnostic: true`, `label`.
- **`fact`**: `source: facts`, `addon`, `key`, `op: eq | ne | ge | gt | le | lt | between | approx | type | in | matches | contains | exists | missing`, `value`, optional `tolerance` (for `approx`), optional `which: last | any | all` (default `last`), `scope`, `diagnostic: true`, `label`.
- **`log-sequence`**: `source`, ordered `sequence: [{ contains | equals | pattern, within }]` (`within: 1..600` seconds on items after the first; source must use `format: entries`), `scope`, `diagnostic: true`, `label`.
- **`state`**: read-only game probe (`probe`, `op`, `value`, optional `tolerance`, `diagnostic: true`, `label`) plus probe-specific fields:
  - Core probes: `addon-loaded` (`name`), `global-value` (`global`, optional `path`), `frame-shown` (`frame`), `money`, `bag-free-slots` (optional `bag` `0..4`), `item-count` (`id`), `frame-text` (`frame`), `bind-location`, `in-combat`.
  - Plan.REV 5 probes: `frame-rect` (`frame`, `field: width|height|left|right|top|bottom`), `frame-overlap` (`frame`, `other`), `frame-alpha` (`frame`), `frame-strata` (`frame`), `frame-texture` (`frame`), `frame-enabled` (`frame`), `cvar-value` (`name`), `tooltip-line` (`tooltip`, `line`, optional `side: left|right`), `is-secure` (`global`, optional `key`).
- **`snapshot`**: evaluates a bounded ephemeral table published by `CheckThat.Snapshot(addon, key, tbl)` (`addon`, `key`, `path`, `op`, `value`, optional `tolerance`, `diagnostic: true`, `label`).

Optional `count: { min: 2 }`, `count: { max: 0 }`, or `count: { exactly: 1 }` belongs inside a `log` or `fact` assertion. Step-level `call: { addon: MyAddon, entry: status, args: [] }` works on auto and manual steps and publishes `[MyAddon] entry.status=<result>`.

## Hard rules (enforced by `ct.py validate`)

- Never assert a step's own result line (`[ct] step <its id> ...`). Check it on a later step with `scope: run`.
- Never use Markdown (backticks or `**`) in player text, `preamble`, `setup`, `cleanup`, or `expect`. Use native color codes (`|cffffd100Pass|r`).
- Never cite a step number or step ID in `action.text`, `setup`, or `expect`. Name what the player did instead.
- Never put slash commands in `action.text` (except `copy-slash`) or `expect`. Keep commands in `action.commands`.
- Never mention logs in `expect` (`"log in"` / `"log out"` / `"log on"` are fine).
- `wait-event` is valid only on `auto: true` steps.
- `absent`, `missing`, `count.max`, and `count.exactly` on a normal auto step require `timeout`. Background checks use `scope: run`; async steps cannot use these checks.
- No YAML `null` values and no empty required strings.
