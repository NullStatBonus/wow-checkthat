# Proposal

## Why

The `ct-test-plan` skill produces inconsistent test plans: it often leaves multi-action prose unsplit instead of using individual steps or list checkboxes (#440), leaves steps manual when unconditional assertions can settle them automatically (#442), and frames steps with complex, uneven sentences that confuse testers. The root causes are a 5,850-word monolithic `SKILL.md`, a Step 0.4 rule that forces agents to read ~192 KB of specs/schemas/CheckThat's own checklist before asking one question, contradictory bundled examples, and prose-only rules that `ct.py validate` does not yet catch.

## What Changes

- **Progressive-disclosure skill layout**: Slim `skills/ct-test-plan/SKILL.md` into a concise core workflow with a mode router (*New plan* / *Revise after a run*), moving specialized procedures into on-demand sibling files (`schema-cheatsheet.md`, `plan-shapes.md`, `offline.md`, `revise.md`) and trimming `reference.md` into a deduplicated review rubric. Remove `docs/test-plan.md` from required reading and tool-root detection.
- **Blueprint checkpoint and tighter interview**: Inspect the repository first, group related interview decisions with repo-backed defaults, and require an approved **Plan Blueprint** table (scope item/pillar, unit/offline/in-game, auto/manual, evidence, clients) before drafting YAML. Enforce step breakdown (one action per step or a 2–6 item `action.text` checklist), auto-by-default whenever assertions settle the step alone, and short active player sentences.
- **Updated canonical examples**: Fix contradictions in `example.yaml`, `keepthat-tally.bank.yaml`, and `keepthat-tally.alt.yaml`, and add a canonical modern example covering `auto: true`, `fact` assertions, list checkboxes, `errors` (`scope: run`), and `offline:`.
- **New `ct.py validate` quality warnings (opt-in on `purpose`)**:
  - Multi-sentence or compound `action.text` / `expect` strings (suggesting splitting into separate steps or a 2–6 item list, addressing the warning/lint side of #440).
  - Manual steps that have required unconditional assertions without a documented human-judgment reason (suggesting `auto: true`, addressing the lint side of #442) and manual steps whose `expect` omits a button-press prompt.
  - Long/complex player sentences in `action.text` or `expect` (over 25 words per sentence/item) and auto steps with an absence check whose timeout exceeds 60 seconds without a note.
- **Skill evaluation benchmark**: Add a repeatable evaluation suite (`evals/ct-test-plan/` with representative prompt scenarios and a deterministic + rubric scorer) to measure plan quality before and after skill changes.

## Capabilities

### New Capabilities
- *(none)*

### Modified Capabilities
- `test-plan-authoring`: Restructure `ct-test-plan` for progressive disclosure, add the Plan Blueprint checkpoint, enforce auto-by-default and checklist/sentence-simplicity drafting rules, update canonical examples, and add an evaluation suite.
- `test-plan-format`: Add opt-in `ct.py validate` quality warnings (on plans that declare `purpose`) for multi-sentence action/expect strings, manual steps that could be auto, manual steps missing a button-press prompt, and overly long player sentences.

## Impact

- **Skills & packaging**: `skills/ct-test-plan/` (`SKILL.md`, `reference.md`, new sibling guides, updated examples) and `Makefile` (`build-plugin` sed over all skill `.md` files).
- **Tools & tests**: `tools/ct.py` (new opt-in warnings in `wording_warnings` / `quality_warnings`), `tools/test_ct.py` (update skill-text tests to check across the split skill folder; add tests for each new validator warning and for the updated golden examples).
- **Evaluation**: `evals/ct-test-plan/` (benchmark scenarios, fixture repos/diffs, and rubric/automated checker script).
- **Docs**: `docs/skills.md` and `docs/authoring-plans.md` updated to describe the new workflow and warnings.
- **No addon code (`CheckThat/`) changes**: Addon TOC versions, `CHANGELOG.md`, and release tags stay unchanged. Addon UI changes for single-item and Expect checkboxes remain tracked in #441.
