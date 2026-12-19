# Review rubric and CheckThat specifics

Use this checklist when reviewing a plan before handoff. Rules enforced by `ct.py validate` are omitted unless human judgment is needed.

## Review rubric

### Scope & separation
- Every changed requirement or scenario that a fake game cannot prove has at least one step.
- Logic a unit test or `offline:` block can prove has no in-game step.
- Nearest unchanged behavior has one regression step; negative and combat cases exist where relevant.
- Steps for one client carry `clients`; shared steps omit it.
- Foundation plans: 8–12 steps, one section per pillar (1–2 steps each), one stated character, a safe threshold crossing where possible, verified restoration, and exclusions named in the preamble.

### Evidence before handoff
- For a verified subset, use `ct verify-addon --handoff DIR` with the original plan. Send the client command with that import. A shortened copy has a different digest.
- Use `background: true` for independent checks that can finish while another step has focus. Test early and late evidence. Keep calls, setup and reloads in foreground steps.
- Name the remaining player decision on the card. Use a single Expect string for alternative verdicts. Each list item becomes a checkbox. Collect measurable facts automatically when the step opens.
- Replay can supply expected evidence. Exercise the actual reporting callbacks in addon tests. For reloads, test that a stale pre-reload reading cannot pass when the fresh reading is missing. After installation, reload before starting a new run and check the loaded version against the compiled plan.

### Step breakdown & player clarity
- Each step has one clear action and one expected result, OR uses a 2–6 item list (`action.text` / `expect`) so the card renders checkboxes.
- Sentences are short (<=25 words), active voice, one fact each; no Markdown; no step numbers/IDs in player text; no slash commands in `action.text`/`expect`; no log words in `expect`.
- New UI checks say *where* it appears, *which way* it grows, and *what* it shows ("It shows" is not enough).
- Keep destructive steps out of foundations. Review optional live probes against the side effects checklist in `plan-shapes.md`.

### Automation & evidence
- Steps with unconditional log lines, facts, or state probes are `auto: true` (`verify: [assertions]`), not manual.
- Manual steps exist only for visual/audio/unlogged checks, end `expect` with a press prompt (`Press Pass.`), and explain any visual check in `notes` when assertions are also present.
- Auto absence steps (`absent`, `missing`) use `timeout <= 60` unless `notes` justifies a longer window.
- Log assertions match the stable part of an unconditional line written at the decision point (not a startup line like `hooked ...`), judged against `$CT/docs/debug-logging.md`.
- Steps with no log evidence use `verify: [player]` and carry a `notes` entry naming the missing line/fact for section 5 (Gaps).
- Settings-dependent plans use the addon's test-settings mode (setup step: debug on, test-settings on, `/reload`; final step: test-settings off + restore assertion), never per-step setting mutations.
- Final no-Lua-error step uses the quiet `errors` source with `scope: run`.
- Review each `ct.py replay-flow` revisit warning against the step text. Also replay the actual compiled import.

### Repository and compiled checks

Read the addon's instructions, Makefile, CI and test folders. Use existing validation, build and verification targets, including any that compare committed plans with compiled output. Check what each one runs. Reuse the project's output path, normally `build/<name>.ct`. Inspect replay hooks before running them. They execute local Lua. Use the same trusted file for full replay, focused verification and compiled replay. Never use a hook to force an automatic pass.

Use `ct replay-flow <plan> --hooks <file>` for the authoring YAML. Omit `--hooks` if no hooks are needed. If the repository provides a compiled-import replay target, use it on the exact import file for each target client. The verifier also replays the selected cards when it generates a handoff import.

Check the verdict of every applicable step on each client. Use `ct offline --client both` with `offline.tocs`. When the repository supplies both TOCs and scenarios, run `ct verify-addon <addon> <plan> --expect-version <target> --offline-only` with `--hooks <file>` when applicable. Inspect the report for missing coverage. Use the full verifier with existing evidence to identify remaining live checks. See `$CT/docs/verification.md` for the report and player guide.

### Rendered handoff

For a rendered handoff, use `$CT/docs/visual-setup.md` for the agent, skills, Playwright, Chromium and optional Playwright MCP setup. Check `$CT/schema/test-plan-v2.schema.json` is installed. Then author `ct: 2` with one `visual` declaration on every expanded card. Use `{exclude: nonvisual}` or `{exclude: native-only}` only where applicable. Otherwise name a bound target alias, `at: before|after`, and 1–16 required checks. Use the existing version 1 review mappings and the card ID as the capture checkpoint. Bind the live addon-created frame via `ctx.capture(cardID, {alias = frame})`. The only input is a before/self center click with one callback and a required `receivesPointer` check. Follow `$CT/docs/authoring-plans.md#declare-rendered-checks` and `$CT/docs/addon-tests.md#verify-rendered-plan-cards`. Compile with reader revision 6 and run `$PY $CT/tools/ct.py check-plan ADDON PLAN --visual --out build/visual.json`. Supply local art when required. Use `--visual-profile synthetic` only for synthetic fixtures. Keep native-only judgments and real player results separate. An offline check without `--visual`, a missing observation or an incomplete rendering does not qualify a rendered handoff.

### Background example

This independent observation uses the existing RowCheck facts source. The reporting callback must emit fresh evidence for this run.

```yaml
- id: row.saved
  title: Saved selection loaded
  background: true
  auto: true
  action: { kind: wait-event, text: Wait for the list to load. }
  expect: The saved selection is row 12.
  verify: [assertions]
  assertions:
  - { kind: fact, source: facts, addon: RowCheck, key: restored, op: eq, value: 12, label: Row 12 loaded from saved data }
```

Test the actual reporter while an earlier card has focus, with the card hidden and after focus moves. Verify the tracker advances without Pass. Missing evidence must stay unverified. Reject stale evidence from a prior run. Use `scope: run` for background absence checks and judge them at run end. Reserve `async: true` for a single check at startup against retained evidence.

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
- Determine the minimum compatible version from the required behavior and both TOCs. Verify the actual numeric fact and its producer. For a floor of 0.1.0, use `op: ge`, `value: 100` and label it “0.1.0 or newer”. Test the minimum (100) and newer (101) pass and an older build (99) cannot pass. Test missing or stale facts too. Use `eq` only when the plan deliberately requires that exact build.
- Keep the floor distinct from `--expect-version`, which identifies the exact build being verified. Investigate version lag warnings against supported builds. Never bump an addon to silence one. A replay parameter alone cannot prove the addon emits the right fact.
- **CheckThat itself:** an `auto` step runs `/ct version` with a `fact` assertion `key: version`, `op: ge`, `value: major*10000 + minor*100 + patch` (1.1.0 is `10100`), and a `facts` log source.
- **An integrating addon:** reports its own `version` entry/fact the same way (for example KeepThat uses `entry.version`, `ge 700`).
- **Any other addon:** a manual step asking the player to read its version in the AddOns list and press Pass. `ct.py report --expect-version` catches a run of another build, because every run records the tested addon's version.
