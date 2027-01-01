---
name: ct-verify
description: Review open or finished CheckThat (CT) runs against their plans. Separate foundation results from live feature evidence by client and build. Collects the saved variables, matches each step to its recorded result and evidence, compares runs across characters, and reports pass, fail, unverified and contradicted steps. Use when the user asks to verify, check or review a finished CT run, a /ct export string, or a copied /ct log report.
---

# Verify a CT run

Report what a run recorded against what its plan asked. Report only. Never edit a plan, never run the game, never put raw saved variables in Git. Read [reference.md](reference.md) for detailed record fields, step-accounting edge cases, and follow-up command rules.

## 0. Locate the tools

The tools root holds `tools/ct.py`, `tools/sv2json.lua`, `CheckThat/Model/Json.lua` and `CheckThat/Model/Plan.lua`. A path counts as the root only when all four exist under it.

1. Try `ct/` beside this file.
2. Else try `../ct-test-plan/ct`, the bundle `make install-skill` puts next to this skill. Use `../ct-test-plan/.venv/bin/python` as `$PY` if it exists. A plugin or toolkit install has no private Python: use the per-user Python that `ct setup` creates when it exists: `$XDG_DATA_HOME/checkthat/venv/bin/python` (default `~/.local/share/checkthat/venv/bin/python`; on Windows `%LOCALAPPDATA%\checkthat\venv\Scripts\python.exe`), else `python3` when `python3 -c "import yaml, jsonschema"` succeeds. If neither works, stop and tell the author to run `python3 $CT/tools/ct.py setup` once.
3. Else try two folders up from this file (the skill runs inside the checkout). Use `$CT/.venv/bin/python` as `$PY` if it exists, else `python3` under the same import check and stop rule as step 2.
4. If none is a root, ask: "Where is your CheckThat checkout?" Say that `make install-skill` in it sets up all three skills (`ct-test-plan`, `ct-verify`, and `ct-write-tests`). Do not use the working directory.

Read `$CT/VERSION` and report the tools version (or say you use the checkout). If a trusted checkout is available, verify installed copies before running (`$PY <checkout>/tools/ct.py doctor --tools --compare-skills <skills-parent>` and `$PY <checkout>/tools/verify_toolkit.py --installed "$CT"`); on mismatch, switch `$CT` to the checkout while preserving installed files. `collect` needs no `luajit`. Always pass `--plan <plan>` when verifying another addon's plan.

## 1. Establish scope

Inspect supplied plans, compiled files in `build/`, configured paths, and existing evidence first. Ask one question at a time only for unresolved choices:

1. **Plans:** Which plan files ran (including partner files for `<name>.<role>.yaml` role sets)?
2. **Results:** Prefer WoW SavedVariables (`CT_WOW` via `$CT_ENV`, `.ct.env`, or `~/.checkthat.env`) or a `/ct export` string; treat pasted `/ct log` output as partial evidence only.
3. **Evidence folder:** Reuse the supplied folder or use `evidence/` in the working directory (never inside the skill folder; remind the author to keep it out of Git).

## 2. Collect

Always collect before asking for more in-game steps, and pass `--dest` every time:

- SavedVariables: `$PY $CT/tools/ct.py collect --wow <game folder> --plan <plan> --dest <evidence>` (or `--src <WTF folder>`).
- Export string: `$PY $CT/tools/ct.py import-results <string or file> --dest <evidence>`.

Run `$PY $CT/tools/ct.py status --dest <evidence>` immediately after collecting. Report any unreadable revision, conflict, decode error, or run near the 2 MB export limit before reading steps. Stop if `collect` exits `1` on a decode error.

## 3. Bind each run to its plan

1. Compile each plan (`$PY $CT/tools/ct.py compile <plan> -o <file>.ct`) to get its 8-hex digest, or read `CheckThatDB.planStore[<digest>]` via `$PY $CT/tools/ct.py sv2json <evidence>/sv/<CheckThat copy>`.
2. Match each run's `planDigest`. If the exact plan cannot be established, say so upfront and judge only recorded verdicts. Runs from a different or edited plan do not count for that role.

## 4. Read each step

Separate **foundation** checks from **live feature** checks using the source plan, category IDs, actions, and prerequisites (compilation drops `purpose`). Group results by `client`, game `build` (and per-attempt `attemptBuilds` / `finishedBuild`), addon `targetVersion`, and `planDigest`. Keep Classic Era and Forever separate.

1. Run `$PY $CT/tools/ct.py report --dest <evidence> --addon-src <addon folder> --plan <plan file>` (or `--expect-version <version>`) and relay every `warning:` before reading steps. Runs with a version warning do not count for the target build.
2. Inspect failures with `report --failed-only`, `show <run> <step>`, `report --format json [--lines] [--stacks] [--strict]`, `diff <run A> <run B>`, `trend`, and (when offline predictions exist) `drift <plan> --dest <evidence> --expect-version <version>`.
3. For every step, read the attempt record (`claimed`, `by`, `evidence`, `outcomes`) separately from effective `verdict` and classify:
   - **Contradicted:** `claimed` is `pass` or `partial` while a required assertion in `outcomes` is `fail` (diagnostic assertions never contradict).
   - **Unverified:** required assertion found no evidence (missing log line, etc.).
   - **No evidence:** step has no assertions (suggest one log line or fact that would prove it).
   - Cite run ID, revision, step ID, attempt number, assertion index, `rule`, and deciding `hits` or `excerpt` (see [reference.md](reference.md) for `formatRev`, `writerVersion`, `errorCoverage`, and complete vs pending/skipped/deselected/inapplicable accounting).
4. **Rendered plan evidence (`ct: 2`):** Read the rendered card report beside the reviewed import, matching plan, scenario, client, and input fingerprint. Report failed or incomplete browser checks separately from Lua assertions and player checks; neither `--visual-profile synthetic` nor an interactive `--live` session replaces a pending in-game judgment (see `$CT/docs/visual-setup.md`). Never share private session URLs or screenshots without permission.

## 5. Plan sets: compare across characters

For each `reviewer` line naming partner role files and step IDs: resolve one eligible run per role (matching digest, latest revision, distinct character—ask for run IDs only if ambiguous), mark missing roles `unverified`, and report each cross-character relationship as held, broken, or unverified with citations.

## 6. Recommend the smallest follow-up

Read the author's `ct check-plan` report if available (treating `ready` as offline evidence only). Resolve missing files, version warnings, and plan faults before asking for player actions. Group only unresolved steps by client, build, and category ID, giving one player action and expected visible result without asking the player to inspect logs (see [reference.md](reference.md) for `/ct run`, `/ct rerun`, `/ct focus`, `--handoff` vs `--diagnostic-handoff`, and capture dependencies).

## 7. Report

- Start with a one-line `status` health summary.
- Give separate foundation and live feature counts by client and build (including pending, skipped, deselected, inapplicable, and missing records, with denominators and scope).
- Print one table per run (`step`, `effective`, `claimed`, `by`, `evidence`, `citation`), cross-character results, and short lists of contradicted steps, unverified steps, steps with no evidence, and suggested assertions.
- If a failure is a plan fault, point the author to the `ct-test-plan` skill's "Revise after a run" section. For a reproduced numeric fact failure, point to `ct replay --fact` in `$CT/docs/verification.md`; for an addon regression test, point to `ct-write-tests`. Never edit the plan or commit `evidence/`.

## Rules

- Report only. Never edit a plan, never send input to the game, never open or answer a game prompt.
- Keep raw saved variables and collected evidence out of Git. Anonymize character names if quoting a fixture.
- A missing run or plan is "unverified", not "pass".
