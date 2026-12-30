# CheckThat

## Documentation

When player-visible behavior, a setting, or a command changes, update the supporting docs in the same change.

- Keep `README.md` as a short landing page (headline features, quick start, and essential commands only). Put detailed settings in `docs/settings.md`, full slash commands (including `/ct get`/`set` keys) in `docs/commands.md`, “Good to know” limits, edge cases, and bug reporting in `docs/faq.md` (and error fixes in `docs/troubleshooting.md`), and how a feature behaves with its debug log lines in `docs/features.md`. Plan writing is in `docs/authoring-plans.md`, evidence collection in `docs/harvesting.md` and the skills in `docs/skills.md`.
- Keep the shared documentation style across the addon suite: `# <Addon> — <Page>` H1, banner image, bold `·`-separated nav bar (`Overview`, `Settings & Setup`, `Commands`, `FAQ & Troubleshooting`, `Changelog`, with the current page bold and unlinked), `---` divider, and sentence-case H2/H3 headings. Keep `docs/listing.md` in the `# Store listing` (`## Fields` table + `## Description`) format.
- Update `docs/agent-integration.md` (the contract coding agents follow to integrate an addon) when the public API, the plan revision, the newest offline level, the `ct test` `ctx` API, the released version or an integration rule changes. Raise `doc` only when integration rules change, at most once per PR or release. Keep one Upgrades row for the pending revision and edit it throughout development. Document optional fixtures in `docs/addon-tests.md` without a revision bump. `tools/test_ct.py` fails until it matches the code.
- Update the CurseForge/Wago text in `docs/listing.md`. Update its summary when the headline behavior changes.
- Name only addons and tools CheckThat integrates with. `tools/test_ct.py` fails when the README or `docs/` names an unrelated one.
- Update `docs/test-plan.md` with the relevant manual checks. Keep section numbers unique and in order.
- Document every new setting in `docs/settings.md` and include its value in the debug report.
- Check the report with `/ct log`.
- Record what a client or another addon provides in `docs/contracts.md` whenever a probe or source review measures it.
- `tests/test_readme.lua` checks the command list in `docs/commands.md`.
- Keep `schema/test-plan.schema.json` and the plan format specs (`openspec/specs/test-plan-format/`) in step with `CheckThat/Model/Plan.lua` and `tools/ct.py`.

## Addon UX

Before changing a screen, audit the current player task, failure states and cues worth keeping. Review an interactive HTML example with representative data and get owner approval before changing visuals. Use public LibThatThat controls for addon presentation. Keep data, decisions and protected actions in the host. Request missing reusable capabilities upstream.

Preserve the compact card, category progress segments, written verdicts with color accents and quiet header actions. Keep the tracker disclosure separate from the selected label. Check a mixed run, a long category, empty Results and a narrow card.

Keep Home first, then feature pages, optional Advanced, Profiles and About. Use the shared Profiles page. Match the active profile label to its header without changing stored keys. Group distinct tasks with quiet ruled headings. Fit controls to labels, place related actions left to right and wrap when needed. Keep icon actions unboxed unless explicitly requested. Test the affected flows at narrow and wide sizes on Era and Forever. Start with `tests/test_options_ltt.lua`, `tests/test_card_ltt.lua` and `tests/test_tracker_picker_ltt.lua`.

Maintainers with a local `wow-addon-ux` checkout can consult **CheckThat, Settings and Power tools** in `guide/index.html` and run `python3 "${WOW_ADDON_UX:-$HOME/projects/wow-addon-ux}/check.py" CheckThat` from this repository for Settings changes. This is optional. Keep all required guidance and tests here. Never require that checkout for builds, CI or review. Capture cross-addon decisions there when available and carry each approved rule into the affected host tests.

## Testing

- For UI changes, check the affected flow on Classic Era and WoW Forever with CheckThat `--confidence`.
- Read confidence per claim under **What this result covers**. Keep owner approval of new visual designs and live-only checks.

- Fill real gaps only. Before adding a level 9 model, run `make ui-source`, check the matching source inventory and CTProbe evidence, and reuse existing providers. Fix loader, XML wiring or engine dependencies where needed. Do not port working Blizzard Lua or add behavior to intentional empty hooks. Before committing new models run `make ui-source BASE=<trusted pre-change tree>` and resolve overlaps (see docs/maintaining.md).
- Cover each new behavior with a focused test. Confirm it fails for the intended reason before the fix and passes after it. If the code already exists, temporarily break the behavior to confirm the test catches it.
- During edits, run only affected tests. Once behavior and output formats settle, run the affected callers together and each affected end-to-end workflow once. Reuse passing results until a relevant input changes or a failure needs investigation.
- `make test-affected` picks and runs the tests that your change can affect, and prints the reason for each one. `LIST=1` only prints them. It is on trial until 2027-01-21 (#1087): the list below and the one full run still count. See docs/maintaining.md (Affected tests).
- Before you push a working branch, run the tests for what changed. Count the full suite separately under Testing by development stage.
  - Docs, `README.md`, `CONTRIBUTING.md`: `.venv/bin/python tools/run_py_tests.py test_ct.ToolkitLinks test_ct.AgentContract test_ct.NamedTools test_ct.ReadmeSkills`, `luajit tests/test_readme.lua` and `luajit tests/test_docs_settings.lua` (a few seconds).
  - `CheckThat/`: the module's tests, `test_smoke`, `test_layers`, `test_locale` and `make check`.
  - `tests/harness.lua`, `tests/fake_*.lua`: the level 9 files that use the changed model.
  - `tools/<name>.py`: `tools/test_<name>.py`.
  - `policy/`, `tools/gates.py`: `make test-rego` and `tools/test_gates.py`.
  - `plans/`, `schema/`: `make build`, `tests/test_plan.lua` and `tests/test_replay.lua`.
- For client comparisons, select the UI sources explicitly and confirm which providers loaded. Check exit codes and fresh outputs. Keep timed benchmarks separate from competing workloads.
- Keep manual checks short and few. Give each check one player action, then a `Check:` line that states the expected result in words a player understands. Put the log line or saved variable that proves it on a separate `Log:` line for the reviewer. Never ask the player to read or interpret a log line.
- Give only essential setup before the action, but name everything the check depends on.
- Verify the result from debug logs or saved variables wherever possible. Add missing evidence in the same change.
- Keep raw saved variables and debug output out of Git. Anonymize any fixture derived from them.
- Each module's tests live in `tests/test_<module>.lua` and run alone with `luajit tests/test_<module>.lua`. `tests/harness.lua` builds the fake client. It models protected frames, combat, state drivers and OnShow and OnHide; `test_combat` plays the combat paths through the real `/ct` handler. `test_smoke` loads every file the TOC lists, with the real Ace3 libraries, and `test_options` validates the settings tree with AceConfig's own validator.
- Harness helpers: `T.same` names the first differing path, `T.raises(fn, text)` checks the error text, `H.stub(t, key, value)` and `T.finally(fn)` undo after the test even when it fails. `luajit tests/run.lua <file> <test name>` runs one test by name and fails when none match.
- `make mutate` is a mutation check of the Lua suite (`tools/mutate.py`): it applies one small change at a time to `CheckThat/`, reruns the suite and lists the survivors (changes no test noticed). It is on demand and not part of `make test`. Read the survivors when you change addon logic and add a test for each real gap. CI does not run it.
- Python tools have tests in `tools/test_*.py` (run by `make test`).
- `make test` runs build, Lua, Python and policy tests in order. Lua files and Python scheduling units run in parallel with `JOBS=N` (default up to 8 cores, `JOBS=1` is serial). All runs on the computer share the test slots of `tools/slots.py`, so do not set `CT_SLOTS=off` locally. Manual CI partitions each language separately. Keep `ci-python` in the Makefile in sync with all Lua inputs Python reads, including `build/export-runs.json`, `build/hits-run.json` and `build/ctprobe-gaps-run.json`. Focus with `make test-fast FOCUS=test_plan.lua` or a specific Python unittest.
- Each `tests/test_level9_*.lua` file runs alone and shares its helpers through `tests/level9_helpers.lua`. `both`, `helpers` and `helpers2` queue a hook and `W.finish()` runs the queued hooks as steps of one run for each client and level. Describe a hook that leaves a global another hook reads with `solo = true`.
- Replay a CheckThat plan in the fake client before a tester runs it: `luajit tests/replay_plan.lua build/plans/<plan>.ct [hooks.lua]`. A plan has a hooks file in `tests/replay/` when a step needs more than a Pass, and `tests/test_replay.lua` replays it on every `make test`. In-game runs are for what the addon does.
- Reserve in-game checks for what unit tests cannot prove. Read the copied `/ct log` report or saved variables yourself. Ask for an on-screen observation only when neither captures the result.
- Read the player's copied saved variables in `../shared-addon-resources/saved` (or run `tools/ct.py collect`) before asking for more in-game steps.

## Conventions

- **Game calls live in `Core/Adapter.lua` only.** Every function the game provides is read there, guarded and in `pcall`, returning nil when missing. `Model/` has no game globals; it gets `Adapter.Env()`. Unknown data is nil, never 0 or false. One exception: `UI/` and `Debug/` build, anchor and style their own frames (`CreateFrame`, `UIParent`, frame methods). A guard cannot stand in for a missing frame. `tests/test_layers.lua` fails when `Model/`, `Options/` or `Core/` (outside the adapter) uses a game global.
- **Logic is plain Lua.** `Model/` runs under `luajit` with a fake environment.
- **No input automation.** Every protected action stays a real player click or keypress. The runner shows text to copy, a button the player clicks, and reads logs and state. Slash commands and macro bodies come from the allow list in `Model/Plan.lua` (`Plan.SLASH`); a plan cannot extend it. Imported data is never executed.
- **Every player-facing sentence is `L["The whole English sentence"]`.** No concatenation, no variable keys. `tests/test_locale.lua` enforces this. See `docs/localization.md`.
- **New files go in both TOC files in the same order** (`make check` fails otherwise). `Libs/` is loaded by `embeds.xml`.
- **Plan text is not Markdown.** Text a player sees in a plan uses native color codes (`|cffffd100text|r`), never backticks or `**`. Validation rejects Markdown. See `openspec/specs/test-plan-format/`.
- **No AI or tool names in game.** Player-facing text never names Claude or any other assistant. Say what the player does, such as "so the game saves the log".
- **Chat text** never contains a raw `|`; double it.
- Choose game API code paths by checking whether the function exists, never by the client's name (the client is told apart by interface number).
- Persistent visuals default to a pure black background, with a user-selectable opacity. Draw no fill, border, or texture at zero opacity. Keep text and icons dimmable and avoid bright fixed-position fills.
- For each new UI control or screen, check Blizzard UI source and popular addons for an established pattern. Use a standard control when available. If a custom control is necessary, keep the standard fallback where the custom control is unavailable.
- Follow `DESIGN.md` for settings pages, control sizes and help text.

## Compatibility

- Keep every change backward compatible. What a released version wrote or accepted keeps working: saved variables, plan files (`ct:`), run records (`Run.MAJOR`, `Run.FORMAT_REV`), import and export strings (`!CT1!`), census manifests (`format`), offline blocks, replay hook files, and `tools/ct.py` commands and output.
- Change a versioned format only by addition: add an optional key, never remove, rename or change the meaning of one. Readers ignore keys they do not know. Raise the revision for an addition. A break needs a new major version, and the reader keeps reading the old one.
- Migrate saved variables forward at load, and only from a known older shape. Never delete player data a migration cannot rebuild.
- A stricter offline check (fake client, `ct offline`, replay) fails only a plan that opts in to it with a declared `level` in its offline block. A plan without the level keeps its old result and gets a warning. New plans from the skills declare the newest level. A check that fails only code the game itself rejects (the Lua 5.1 scan, the hidden globals) is a fix and needs no level.
- Add a test that reads the old shape whenever a format or offline check changes.
- Break compatibility only with explicit approval. Name the break in `design.md` and under `Changed:` in `CHANGELOG.md`.

## Backlog

- Track deferred work and future ideas as GitHub issues (`gh issue create`), not in repo files. When a change or review defers something, open the issue in the same session and name it in the change's `design.md` (Non-Goals) when there is one.
- Issue text describes the gap, the code involved and a possible approach; no personal names.
- Check open issues (`gh issue list`) before proposing new work.
- When ranking work, identify the affected author or player, supported version
  and client, available evidence and a check for success. Include external addon
  authors. Check open issues and recent fixes for duplicates. Label uncertain
  reports as needing reproduction.

## OpenSpec, Git, and releases

- **Change gates.** Keep the checks in `policy/gates.rego` for commits, pushes, tags and PRs. Fix a false block in the rule and its test. Never bypass a hook. See `docs/maintaining.md` (Change gates).
- **Working branches.** Run the tests for what changed (see Testing), then push the branch by name: `feature/`, `feat/`, `fix/`, `docs/`, `perf/`, `refactor/`, `test/`, `chore/`, `build/` or `ci/`. The hook checks the rules. Neither the push nor the merge needs `make verify` or `make verify-release`.
- **Merge checks.** Follow Testing by development stage. Keep post-merge CI on `main`. No additional local run for merge.
- **Stacked PRs.** Merge each child PR into its parent branch first. Then merge the parent into `main` once, so GitHub checks the whole stack in one run.
- **Releases, tags and all other pushes.** Require a passing `make verify` stamp for the exact tree being pushed or tagged. This includes direct pushes to `main` and any push the hook cannot read. Reuse a valid stamp. `make verify` already runs `make test` and `make check`. Use `JOBS=2` to limit memory.
- Follow the matching workflow under `.claude/skills/`. The archive procedure is in `.claude/skills/openspec-archive-change/SKILL.md` (`/opsx:archive` in Claude Code).
- **Bump the version only when addon code changed.** Addon code is any file under `CheckThat/`, the folder `.pkgmeta` ships. A change that touches only tools, tests, skills, docs, README, `Makefile`, `openspec/` or CI leaves both TOC versions, `CHANGELOG.md` and the release tag alone. Archive it without a bump. Check `git diff --stat` for `CheckThat/` before you bump.
- When addon code changed, bump the version once per OpenSpec change when its specs are applied to `openspec/specs/` during sync or archive. If `/opsx:sync` already set the version, keep it at archive.
- Set the same `## Version:` in `CheckThat/CheckThat_Vanilla.toc` and `CheckThat/CheckThat_Camelot.toc`. These are the only files that hard-code the addon version. Set `checkthat:` in `docs/agent-integration.md` to the same version in the bump commit.
- Before 1.0, bump minor for a new capability or player-visible feature and patch for a fix or modification to existing behavior. From 1.0 onward, follow semantic versioning. Breaking saved settings or data requires a major bump from 1.0 onward.
- Archive before committing, pushing, or opening a PR for the change. Keep the code, synced specs, archive, and (for addon code changes) the version bump and matching `## X.Y.Z` changelog section in the same commit. Name the new version in the commit message when there is one. A change still active in `openspec/changes/` is ineligible for commit.
- Write `CHANGELOG.md` at archive, only for a version bump. Order entries by `New:`, `Changed:`, `Fixed:`, and `Removed:`. Bold the main item. For each fix, say what players saw before. Write each entry as one short `- ` bullet line in ASD-STE100 Simplified Technical English. Use active voice, simple tenses, common words, one fact per sentence, and at most 20 words per sentence. Describe what players see. Put settings-page, debug-report, and implementation details in the `docs/` guides (`docs/settings.md`, `docs/features.md`).
- Tag a release only when the TOC version changed. If the TOC version is the same as the last tag, do not tag, publish or release.
- To publish an addon release, tag the archive commit `vX.Y.Z`, matching the TOC version, and push the tag as described in `docs/publishing.md`.

## Completion summary

- Start the final message of a finished change, review or investigation with a summary of at most five sentences, in ASD-STE100 Simplified Technical English.
- Give the result, how you verified it, the main risk, what stays open and what the author must decide. Skip what does not apply.
- Put any full report or draft after the summary, uncut.

## Jev judgments

- When the evidence leaves a cause unclear (plan or addon fault, addon or fake client drift), ask a Jev tool if one is available, at any point in the work.
- Report the answer with its probability. Below 0.8, the cause is unknown: look for more evidence or say so. For a "no", use 1 minus the "yes" probability.
- Tests, log lines and `ct.py` results outrank Jev.
- Send only the excerpt the question needs, without character names. Never send API keys, whole saved variables files or evidence folders.
- Never call Jev from an addon's code, tests, tools or build scripts. Their results stay deterministic.

## Testing by development stage

- **During development, run FOCUSED tests only.** Use `make test-fast FOCUS=...` or the smallest relevant test command. Exercise affected player flows on both simulated clients. Do not run exhaustive suites on intermediate edits, saves, pushes or playtest installs.
- When the code is complete, use CT Visual in a browser to test the affected addon window on Era and Forever.
  Verify the changed state, clipping, overlap and expected interaction. HIGH confidence never waives this.
  Fix defects and recheck affected cases. Missing, failed or incomplete browser checks block playtesting.
- After direct and visual checks pass, prepare the final build for an authorized install on both clients.
- Keep automatic full CI on main. Resolve any main failure issue before merging more work.
- After owner playtest approval, open the PR. Account for the full suite once per piece of work.
  PR CI covers `make ci`, packaging, gates and applicable Windows checks.
  For full Linux coverage, use `make test` on the test host over SSH once
  unless equivalent full results already exist or are running for these inputs.
  Count a qualifying manual CI run with all Linux shards and policy checks.
  A preview, focused selection or future main run cannot stand in for a required result.
- Record the commit, results and any skips in the PR. Before a broad run, name the missing
  gate or explicit request. Rejoin pending jobs. Reuse passing results only for matching
  inputs and pins where allowed. Keep independent local requirements and push safeguards.
- Do not repeat the full suite for pushes, merges or fixes. Confirm the selected cases ran,
  preserve the exit status and recheck only failed or affected cases before returning to CI.
  Profile a timeout at the original limit. Preserve assertions, coverage and timeouts unless approved.
  Get fresh playtest approval for player-facing fixes.
  When the full result and required GitHub `test` check are green, ask for separate merge approval.
- For work with no playable changes, keep the applicable checks and approvals. Skip the game install and playtest.
- Before a release tag, require a passing `make verify-release` record for the exact clean commit.
  Reuse a valid record. Join an active run. Otherwise run it once. A missing or failed result blocks the tag.
  A playtest, PR or merge alone never requires release verification.
