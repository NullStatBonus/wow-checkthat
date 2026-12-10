# Design

## Context

See [proposal.md](proposal.md) for motivation.

Currently:
- `skills/ct-test-plan/SKILL.md` is 5,850 words (34 KB) and Step 0.4 requires reading ~192 KB of docs/specs/schemas (including `docs/test-plan.md`, which is CheckThat's own manual release checklist) before Question 1.
- `Makefile` copies all files in `skills/ct-test-plan/` into `install-skill`, `build-plugin`, and `build-toolkit`, though `build-plugin` only runs `sed` (rewriting `ct-test-plan` → `plan`, `ct-verify` → `verify`) on `SKILL.md`.
- `tools/ct.py` already has opt-in warnings gated on `plan.get("purpose")` (`wording_warnings`), called from `print_warnings`, and `tools/test_ct.py` (`GoldenPlans`, `PlanSkill`, `SkillText`, `SkillSplit`, `ReviseMode`, `SkillFlags`) validates the skill files and shipped examples.

## Goals / Non-Goals

**Goals:**
- Reduce upfront context load for `ct-test-plan` by >85% (from ~192 KB to ~15–20 KB for a typical feature plan) via progressive disclosure.
- Make step breakdown (individual steps or 2–6 item `action.text` lists), auto-by-default steps, and short active player sentences both structurally guided (via a Plan Blueprint gate and clean examples) and mechanically checked (via `ct.py validate` warnings).
- Provide a repeatable evaluation suite under `evals/ct-test-plan/` to benchmark generated plans before and after skill edits.
- Keep full backward compatibility with all existing plans, saved runs, and `ct.py` exit codes.

**Non-Goals:**
- No changes to addon code under `CheckThat/` (no TOC version bump, no `CHANGELOG.md`, no release tag).
- Card UI support for single-item `Do` checkboxes and `Expect` checkboxes stays tracked in #441.
- Hard validation failures or new schema fields for per-Expect proof annotations (#440 / #442 schema changes) are out of scope; this change adds non-breaking warnings on plans that declare `purpose`.

## Decisions

### 1. Progressive-disclosure file layout in `skills/ct-test-plan/`
Split the monolithic `SKILL.md` into a lean core plus on-demand sibling guides:
- `SKILL.md` (~1,200–1,600 words): Mode router (*New plan* vs *Revise after a run*), concise tool locator (checking `tools/ct.py`, `schema/test-plan.schema.json`, `CheckThat/Model/Plan.lua`; dropping `docs/test-plan.md`), Phase 1 (Inspect & grouped interview), Phase 2 (Plan Blueprint gate), Phase 3 (Drafting rules focused on step breakdown, auto-by-default, and short active sentences), Handoff Gate, Gaps, and Finish.
- `schema-cheatsheet.md` (~2 KB): Compact YAML structure, action kinds, assertion types (`log`, `fact`, `count`, `sequence`, `state`, `call`), `scope`, `requirements`, and common pitfalls — replacing the upfront 140 KB read of `spec.md`, `test-plan.schema.json`, and `docs/test-plan.md`. (The full schema remains available in `$CT/schema/test-plan.schema.json` only if an edge case arises.)
- `plan-shapes.md`: Foundation plans (pillars, one character, what leaves the gate), plan sets by area, and multi-character role sets — read only when drafting one of those shapes.
- `offline.md`: Offline block (levels 5–9, `tocs`, `hooks`, `tooltip`, `groups`, `reload`, `wait`, `event`) and CTProbe recording workflow — read only when the scope has offline-testable logic or missing recordings.
- `revise.md`: Post-run revision workflow (`4c`, `report`, `show`, `replay --run`, fault classification, `diff`) — read only when revising after a run.
- `reference.md`: Deduplicated review rubric + CheckThat specifics (`Supported addons`, `Log sources`, `Version check`), updated to cite `ct.py replay-flow` and setup steps consistently.

**Build integration:** Update `Makefile` `build-plugin` to run the `sed` rename (`ct-test-plan` → `plan`, `ct-verify` → `verify`) across every `*.md` file in each skill folder, not only `SKILL.md`.

*Alternative considered:* Splitting into two separate skills (`ct-test-plan-new` and `ct-test-plan-revise`). Rejected to preserve the existing user-facing commands (`/ct-test-plan`, `/checkthat:plan`) and `ct-verify` cross-links.

### 2. Inspect-first interview + Plan Blueprint checkpoint
Replace the 12-question one-per-turn interview and one-step-at-a-time raw YAML drafting with:
1. **Inspect first:** Read the diff/OpenSpec change, addon TOCs, log facility, and `ct.py coverage` (when available) before asking anything.
2. **Grouped interview (1–2 turns):** State all code-inferred facts (addon, slash prefixes, clients, debug log) and ask only the remaining author choices (scope if unknown, purpose, roles, locale, output path, settings mode, evidence gaps) in a concise numbered list with repo-backed defaults.
3. **Plan Blueprint gate:** Present a compact table before writing YAML:
   `| Scope item / Pillar | Layer (Unit / Offline / In-game) | Step title | Mode (Auto / Manual) | Evidence | Clients |`
   The author approves or edits the blueprint once, preventing uneven step granularity and missed auto opportunities before YAML is drafted.
4. **Draft & Handoff Gate:** Draft the full plan (or section by section for >10 steps, or step by step if requested), then run `validate --addon-src`, `compile`, `replay-flow`, `lines`, `offline`, and card review, fixing every error and warning.

### 3. Opt-in `ct.py validate` quality warnings (`quality_warnings`)
Add `quality_warnings(plan)` in `tools/ct.py`, invoked by `print_warnings(plan, toc)` and gated on `plan.get("purpose")` (matching `wording_warnings` so legacy plans without `purpose` get zero new warnings):
- **Sentence normalization:** Before counting sentences or words, strip WoW color codes (`|c[0-9a-fA-F]{8}`, `|r`) and strip a single trailing framing sentence if it is a standard press prompt (`Press Pass.` / `Press Fail.` / etc.) or auto-settle note (`The card records the result by itself.`). This avoids false positives on standard framing like `"A tooltip appears. Press Pass."` or `"Chat shows the version. The card records the result by itself."`
- **Multi-instruction Do / Expect:** For any non-`copy-slash` `action.text` string or `expect` string (when not already a list) with >1 sentence (splitting on `[.!?]+\s+` after normalization), warn unless `"on purpose"` appears in `notes`. Suggest splitting into consecutive steps or a 2–6 item list.
- **Long player sentences:** For every sentence or list item in non-`copy-slash` `action.text` and `expect`, warn if word count > 25.
- **Manual step that could be automatic:** For a non-`auto` step that has at least one required assertion (`not a.get("diagnostic")`) and empty/missing `notes`, warn and ask whether it can be `auto: true` (or to note the visual/human judgment in `notes`).
- **Manual step missing press prompt:** For a non-`auto` step, check the `expect` string (or last item of an `expect` list) for a button-press prompt (`\b(press|click)\s+(pass|fail|skip|partial)\b`, case-insensitive). Warn if absent.
- **Long absence timeout:** For an `auto: true` step with any assertion setting `absent: true` or `missing: true` and `timeout > 60` with no `notes`, warn and advise `timeout <= 60` or documenting why the longer window is needed.

### 4. Canonical examples
- Rewrite `skills/ct-test-plan/example.yaml` to demonstrate modern best practices cleanly: `auto: true` version step (`fact`), `auto: true` action step with `action.text` list checkboxes and `log` assertion, a manual UI step with `expect` ending in `Press Pass.` and `notes` explaining the visual check, a final `errors` (`scope: run`) step, and a minimal `offline:` block.
- Fix `keepthat-tally.bank.yaml` and `keepthat-tally.alt.yaml`: end every manual step's `expect` with `Press Pass.`, and put `reviewer:` only on the completing role (`keepthat-tally.alt.yaml`) per `plan-shapes.md`.
- Update `GoldenPlans` in `tools/test_ct.py` to assert `quality_warnings(plan) == []` on every shipped example.

### 5. Repeatable evaluation suite (`evals/ct-test-plan/`)
Create a lightweight, deterministic evaluation harness (no external API keys or network required):
- `evals/ct-test-plan/README.md`: How to run a benchmark (baseline vs candidate skill) against any coding agent.
- `evals/ct-test-plan/scenarios.yaml`: 4 realistic scenarios with self-contained fixture addon folders/diffs under `evals/ct-test-plan/fixtures/`:
  1. `feature-with-log`: Small feature with unconditional debug logging + one pure Lua helper + one UI check (tests unit/offline separation, auto-by-default, and manual press prompt).
  2. `foundation-gate`: Release-gate foundation plan for a multi-pillar addon with settings dependency (tests pillars, 8–12 steps, test-settings mode, `scope: run` errors).
  3. `multi-step-workflow`: Feature requiring a 3-action sequence + negative case (tests step breakdown / `action.text` checkboxes, short sentences, absence timeout ≤60s).
  4. `revise-after-run`: Collected failing run fixture with one plan fault and one addon fault (tests `revise.md` routing, stable step IDs, and fault classification).
- `evals/ct-test-plan/score.py`: Deterministic scorer that runs `ct.py validate`, `quality_warnings`, `wording_warnings`, `size_warnings`, `reference_warnings`, `replay-flow`, and `lines` (when `--addon-src` is given) and computes metrics: error count, warning count, checklist usage, auto-step ratio, max sentence word count, and overall pass/fail scorecard.

## Risks / Trade-offs

- **[Sentence-splitting false positives]** → Abbreviations (e.g., `e.g.`, `v1.2`) or decimal numbers (`1.1.0`) contain periods. Mitigation: split only on `[.!?]+\s+(?=[A-Z0-9|])` (punctuation followed by whitespace and a sentence start) and strip trailing press-prompt/auto-settle boilerplate first; support `notes: ... on purpose` escape hatch.
- **[Existing `test_ct.py` substring assertions break when `SKILL.md` is split]** → `PlanSkill.test_skill_states_the_new_draft_review_and_bundle_rules` and `ReviseMode.test_skill_states_the_revise_rules` grep `SKILL.md` for 37 literal strings. Mitigation: update those tests to read across the skill folder (`SKILL.md` + sibling guides) and verify progressive-disclosure invariants (e.g., `SKILL.md` stays compact, no `docs/test-plan.md` reference, every sibling file linked from `SKILL.md` exists).
- **[Existing `plans/*.yaml` with `purpose` might emit new warnings]** → Mitigation: run `ct.py validate` across `skills/ct-test-plan/*.yaml` and `examples/HelloCT/plans/hello.yaml` during implementation and confirm tests pass cleanly; warnings never change exit code 0.
