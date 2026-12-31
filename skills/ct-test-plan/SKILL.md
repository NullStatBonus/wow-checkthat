---
name: ct-test-plan
description: Develop or revise a CheckThat (CT) in-game test plan for a WoW addon scope (branch, diff, or session). Inspects the repository, maps a Plan Blueprint, drafts validated plan YAML, and runs the handoff gate. Use when the user asks for a test plan, a CT plan, tests for a WoW addon change, or to revise a plan after a run.
---

# Develop a CT test plan

Turn a scope of work into a clear, validated CheckThat plan. Inspect the repository first, reuse agreed choices, and keep every step simple, player-friendly, and automatic wherever evidence allows.

## Mode router

Decide which mode applies before reading extra files:
- **Offline unit tests only** (the author wants `ct test` files, not an in-game plan): use the `ct-write-tests` skill (`write-tests` in the plugin).
- **New or updated plan:** follow sections 0 → 1 → 2 → 3 → 4 → 5 → Finish. Read `schema-cheatsheet.md` and `example.yaml` beside this file.
- **Revise after a run** (the author already ran a plan and has collected evidence): run section 0, then follow `revise.md` beside this file.
- **On-demand guides** (read only when needed):
  - `plan-shapes.md` — foundation plans, plan sets by area, or multi-character role sets.
  - `offline.md` — `offline:` fake-client blocks, Lua hooks, `ct test`, or CTProbe recordings.
  - `reference.md` — final review rubric and CheckThat specifics (supported addons, log sources, version recipes).
  - `$CT/docs/debug-logging.md` — read when evaluating missing log evidence or proposing new log lines/facts.

Do not read `$CT/docs/test-plan.md` (that is CheckThat's own manual checklist) or load the full `$CT/schema/test-plan.schema.json` upfront unless an uncommon field requires it.

## 0. Locate the tools

Require `tools/ct.py`, `schema/test-plan.schema.json`, and `CheckThat/Model/Plan.lua` under `$CT`.

1. Try `ct/` beside this file (bundle install). Pick `$PY` in order: `.venv/bin/python` beside this file (`make install-skill`), the per-user venv from `ct setup` (`$XDG_DATA_HOME/checkthat/venv/bin/python`, default `~/.local/share/checkthat/venv/bin/python`; Windows `%LOCALAPPDATA%\checkthat\venv\Scripts\python.exe`), or `python3` when `python3 -c "import yaml, jsonschema"` succeeds.
2. Else try two folders up from this file (a CheckThat checkout), using `$CT/.venv/bin/python` or `python3` under the same import check.
3. Otherwise request a CheckThat checkout before drafting. Never assume the working directory.
4. Missing `yaml` or `jsonschema`? Stop and recommend `python3 $CT/tools/ct.py setup`. Never claim validation.
5. Report `$CT/VERSION` (or "checkout"). If it differs from `## Version:` in a known checkout's `CheckThat/CheckThat_Vanilla.toc`, warn that the bundle is stale and name the update: `claude plugin update checkthat@checkthat`, the newer toolkit zip, or `make install-skill`.

If a trusted checkout is available, use its Python to check installed tools before running them, even at matching versions. Supply the directory containing the skills as `<skills-parent>`.

- `$PY <checkout>/tools/ct.py doctor --tools --compare-skills <skills-parent>`
- `$PY <checkout>/tools/verify_toolkit.py --installed "$CT"`

Report differences or errors. On failure, set `$CT` to the checkout and use its Python and guides. Preserve installed files.

## 1. Inspect and interview

**Inspect the repository first.** Read the scope (branch diff, OpenSpec change, or session edits), addon TOC files, slash prefixes, debug-log SavedVariable/format, and existing unit tests. When the addon has unit tests or specs, run `$PY $CT/tools/ct.py coverage <existing plans> --addon-src <addon folder>` to see what unit tests (`-- covers: <Requirement>`) already prove.

Reuse prior approvals, repository conventions and existing plans. Inspect Makefile targets, CI, test scripts, trusted hooks and build outputs before choosing verification commands. Ask only about unresolved decisions that affect scope, cost or risk. Group them with a recommended default unless the author prefers one question per turn.

Choices to settle before the Blueprint:
1. **Scope:** current branch, diff range, or this session (if not already given). Summarize what changed and what could break.
2. **Purpose (`purpose`):** `foundation` (release gate: 8–12 steps, one per pillar, one stated character — read `plan-shapes.md`) or `feature` (deep on one feature; record whether kept for regression).
3. **Characters / roles:** one character (default) or multiple roles (`<name>.<role>.yaml` — read `plan-shapes.md`).
4. **Clients & locale:** `classic-era`, `forever-camelot`, or both; target locale (write one plan per locale, never translate).
5. **Output path:** default `plans/<addon>.yaml` (or `<name>.<area>.yaml` / `<name>.<role>.yaml`, adding `.<locale>` for non-English).
6. **Settings:** does any step depend on addon settings? If yes, recommend a test-settings mode (setup step: debug on, test-settings on, `/reload` in that order; final step: test-settings off + restore assertion). Debug goes on first so no lines are dropped. Never overwrite tester settings with per-step commands (see "Test settings" in `$CT/docs/authoring-plans.md`).
7. **Evidence & offline split:** confirm the addon's log source and which behaviors write unconditional lines (or `CheckThat.Report` facts). If the addon has no debug log, say so once, point to `$CT/docs/debug-logging.md`, ask whether to add one now or draft with player checks, and never invent log lines. Put pure logic into `offline:` (read `offline.md`) or unit tests (`ct test`), never into player steps.

## 2. Plan Blueprint

Map the **Plan Blueprint** before drafting YAML. Proceed on agreed scope. If an open decision needs approval, show the relevant rows and wait only on that decision.

| Pillar / layer | Step / mode | Clients / character | Place / window | Prerequisites → effects / cleanup | Evidence / scenario |
| --- | --- | --- | --- | --- | --- |

Start with instrumented foundation capabilities. Trace a real action through the addon to its effect. Keep elaborate journeys optional. Order dependencies first, then group by character, place and window. Resolve unknowns before drafting.
- Keep foundations repeatable and zero-spend. Review player side effects and isolate optional live probes using `plan-shapes.md`.
- Nothing a unit test or `offline:` block can prove gets an in-game step.
- Every in-game step backed by unconditional log lines, facts, or state probes is marked **Auto**, not Manual.
- A foundation plan stays within 8–12 steps (one section per pillar, 1–2 steps each). Any plan stays within 25 steps (<=10 per section); larger feature scopes become a plan set by area (`plan-shapes.md`).

## 3. Draft the plan

Write YAML to the chosen path following `schema-cheatsheet.md` and `example.yaml`. Draft the full plan unless asked to work in sections. Previously rejected steps stay out.

Core drafting rules:
- **Version check first, errors check last.** Step 1 verifies the loaded build (`auto` `fact` check when supported, else manual AddOns list check — see "Version check" in `reference.md`). End the plan with a `scope: run` check on the quiet `errors` source (and test-settings off first when used). Exclude destructive actions from foundations.
- **Break down steps and use checkboxes.** Default to **one player action and one expected result** per step. When one check genuinely requires 2–6 sequential actions (e.g., open bags, move an item, click Run) or 2–6 results, write `action.text` or `expect` as a **YAML list** (one short sentence per item) so the card renders checkboxes. Never pack multiple sentences into a single `action.text` or `expect` string. Draft a compound step only on request and mark `notes: Compound step, drafted on request.`.
- **Short active player sentences (<=25 words).** Write `action.text` as what the player does—keep slash commands in `action.commands` (max 4 lines; no `/script`, `/run`, `/dump`) behind **Run**. Write `expect` as what appears on screen—never mention logs. Use native color codes (`|cffffd100Pass|r`), never Markdown. Never cite a step number or step ID in player text; describe what the player did instead. For new UI, state *where* it appears, *which way* it grows, and *what* it shows.
- **Auto by default.** Set `auto: true` and `verify: [assertions]` whenever unconditional log lines, facts, `call` entries, or state probes settle the step alone.
  - Use `kind: wait-event` on auto steps the player completes by an in-game action.
  - Use `background: true` for independent observations during play. Never combine it with `async: true`.
  - Use `async: true` on auto steps needing no action or window (checked at run start against the whole log; no `setup`, `call`, `reload`, or absence check).
  - Default `timeout` to `120` seconds (5–300s) and note that it counts from when the step opens. For absence checks (`absent: true`, `missing`, `count.max`, `count.exactly`), use `timeout <= 60` unless `notes` explains why a longer wait is needed.
  - Leave a step **manual** only for visuals, sound, or unlogged behavior. End every manual step's `expect` with the button press it needs (for example `Press Pass.`). If a manual step also has required assertions, explain the visual/human check in `notes`.
- **Assertions & evidence.** Prefer `contains` or `equals` over Lua `pattern` (<=200 chars). Use `scope: attempt` (survives `/reload`) by default, `session` only for an earlier step's line, and `run` for run-wide checks. Use `capture: <name>` and `{name}` to carry values across steps. Never assert a step's own result press (`[ct] step <its id> ...`). Mark unlogged steps with `verify: [player]` and `notes: Becomes a log assertion once <addon> logs <event>.`.
- **Step ids stay put.** When editing an existing plan, never renumber or rename a step ID; append new IDs and remove retired steps. Never include raw saved variables or real character names.

## 4. Handoff gate

For new plans, sets and revisions, follow `offline.md` and `reference.md`. Run repository checks.
1. Run `$PY $CT/tools/ct.py validate <plan> --strict --addon-src <addon folder>`, then `compile` into `build/<name>.ct`. Inspect `lines` partial matches. Check Blizzard UI Lua (`ct setup --ui-source` for levels 10–11, or `CT_UI_SOURCE_*` for level 9). For a Blizzard window, check its host and tested interactions on each client in `$CT/docs/stock-windows.html`.
2. Review cards against `$CT/CheckThat/UI/Card.lua` and the rubric in `reference.md`. Use an independent reviewer when available. Report `coverage` and changes since the last run.
3. Require `$PY $CT/tools/ct.py check-plan ADDON PLAN [PLAN ...] --out build/review.json` in import order. Rebuild after edits. Withhold ready status on missing tools, missing proof or failure. Flow replay alone assumes evidence. Report remaining live observations separately.
4. For `ct: 2`, follow the rendered handoff in `reference.md`. Read `$CT/docs/visual-setup.md` for Playwright and MCP. Add `--visual` to the gate. Never substitute browser evidence for a player verdict.

## 5. Gaps

For every step lacking log evidence, offer to open a GitHub issue (`gh issue create`) naming the gap, the code involved, and a suggested log line or guarded `CheckThat.Report` fact (from `$CT/docs/debug-logging.md`), plus one issue for a log facility if the addon has none. No personal names. Use existing authorization or ask once before opening issues.

## Finish

Report: each plan path, each compiled `.ct` path, step counts (auto vs manual), gate results, open gaps, import order (for sets), and the return path (`/reload` or logout, optional `/ct export` when sharing, `ct.py collect`, then `ct-verify`; offer to save `CT_WOW` in `.ct.env` or `~/.checkthat.env` if needed). Do not claim the plan was run in game.

If the author wants a pull request description, offer a handoff block: a "CheckThat plan to validate" section (plan path, `.ct` path, import/start steps), ticked lines for automated checks (`validate`, `replay-flow`, `lines`, `offline`), and one unticked `- [ ]` checkbox per manual check and plan step with its full setup, action, `Check:` and `Log:` text.
