# Review rubric and CheckThat specifics

Use this checklist when reviewing a plan before handoff. Rules enforced by `ct.py validate` are omitted unless human judgment is needed.

## Review rubric

### Scope & separation
- Every changed requirement or scenario that a fake game cannot prove has at least one step.
- Logic a unit test or `offline:` block can prove has no in-game step.
- Nearest unchanged behavior has one regression step; negative and combat cases exist where relevant.
- Steps for one client carry `clients`; shared steps omit it.
- Foundation plans: 8–12 steps, one section per pillar (1–2 steps each), one stated character, at least one real end-to-end threshold crossing, no single-setting restore steps, and exclusions named in the preamble.

### Step breakdown & player clarity
- Each step has one clear action and one expected result, OR uses a 2–6 item list (`action.text` / `expect`) so the card renders checkboxes.
- Sentences are short (<=25 words), active voice, one fact each; no Markdown; no step numbers/IDs in player text; no slash commands in `action.text`/`expect`; no log words in `expect`.
- New UI checks say *where* it appears, *which way* it grows, and *what* it shows ("It shows" is not enough).
- Destructive steps (delete, clear, reset) go last, with `setup` reminding the tester to export first.

### Automation & evidence
- Steps with unconditional log lines, facts, or state probes are `auto: true` (`verify: [assertions]`), not manual.
- Manual steps exist only for visual/audio/unlogged checks, end `expect` with a press prompt (`Press Pass.`), and explain any visual check in `notes` when assertions are also present.
- Auto absence steps (`absent`, `missing`) use `timeout <= 60` unless `notes` justifies a longer window.
- Log assertions match the stable part of an unconditional line written at the decision point (not a startup line like `hooked ...`), judged against `$CT/docs/debug-logging.md`.
- Steps with no log evidence use `verify: [player]` and carry a `notes` entry naming the missing line/fact for section 5 (Gaps).
- Settings-dependent plans use the addon's test-settings mode (setup step: debug on, test-settings on, `/reload`; final step: test-settings off + restore assertion), never per-step setting mutations.
- Final no-Lua-error step uses the quiet `errors` source with `scope: run`.
- Compiled plan passes `ct.py replay-flow` cleanly (every revisit warning checked against step text).

### Multi-plan sets
- Area sets: non-overlapping section/step IDs, each plan has version + setup + final `errors` (`scope: run`) step, every preamble names all partners.
- Role sets: `<name>.<role>.yaml`, each runnable by one character, every preamble names all partners, completing role carries `reviewer:` naming `<partner.yaml> step <id>` and the relationship.

---

## CheckThat specifics

Read these when the plan is for CheckThat itself or an addon that integrates with it.

### Supported addons
A plan names any addon by its folder name. CheckThat knows the commands of the addons in `Plan.SLASH` (`$CT/CheckThat/Model/Plan.lua`, and `SLASH` in `ct.py`). For any other addon, list its prefixes in `commands` (for example `commands: [/my]`): CheckThat offers them only when the addon registered them in game or declared them with `CheckThat.Commands`. `/run`, `/script`, `/dump`, `/console` (except `scriptErrors 0|1`), and another addon's commands are refused.

### Log sources
`LOGS` in `ct.py` (see `$CT/tools/ct.py`) holds the debug-log saved variable, its path, and its format (`strings` or `entries`) for each supported addon. The addon's own source decides when they differ.

### Version check
- **CheckThat itself:** an `auto` step runs `/ct version` with a `fact` assertion `key: version`, `op: ge`, `value: major*10000 + minor*100 + patch` (1.1.0 is `10100`), and a `facts` log source.
- **An integrating addon:** reports its own `version` entry/fact the same way (for example KeepThat uses `entry.version`, `ge 700`).
- **Any other addon:** a manual step asking the player to read its version in the AddOns list and press Pass. `ct.py report --expect-version` catches a run of another build, because every run records the tested addon's version.
