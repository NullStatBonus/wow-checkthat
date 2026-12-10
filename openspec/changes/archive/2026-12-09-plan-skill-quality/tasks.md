# Tasks

## 1. Opt-in quality warnings in `ct.py validate`

- [x] 1.1 Implement `quality_warnings(plan)` in `tools/ct.py` (gated on `purpose`) checking multi-sentence `action.text`/`expect` strings (excluding trailing press-prompt/auto-settle boilerplate and `on purpose` notes), >25-word player sentences, manual steps with required assertions and no `notes`, manual steps missing a button-press prompt, and `auto` absence checks with `timeout > 60` and no `notes`; wire it into `print_warnings`. Verify with unit tests in `tools/test_ct.py` covering positive, negative, `on purpose`, and no-`purpose` cases.
- [x] 1.2 Document the new `ct validate` quality warnings in `docs/authoring-plans.md` and verify `tools/test_ct.py` (`SkillText` and `SkillFlags`) passes.

## 2. Progressive-disclosure skill restructure and canonical examples

- [x] 2.1 Create the on-demand sibling guides in `skills/ct-test-plan/`: `schema-cheatsheet.md`, `plan-shapes.md`, `offline.md`, and `revise.md`, and trim `reference.md` into a deduplicated review rubric plus CheckThat specifics (fixing `replay-flow` and setup-step drift). Verify every `$CT/` path referenced in all `.md` files exists in the bundle.
- [x] 2.2 Rewrite `skills/ct-test-plan/SKILL.md` (~1,200–1,600 words) with a mode router (*New plan* / *Revise after a run*), slim tool-locator (dropping `docs/test-plan.md`), inspect-first grouped interview, Plan Blueprint gate, auto-by-default and checklist/sentence-simplicity drafting rules, and the handoff gate. Verify `SKILL.md` word count is under 1,800 words and links only existing sibling files.
- [x] 2.3 Update `skills/ct-test-plan/example.yaml`, `keepthat-tally.bank.yaml`, and `keepthat-tally.alt.yaml` so every example demonstrates modern patterns (`auto: true`, `fact`, `action.text` list, `errors` `scope: run`, `offline:`, manual `Press Pass.` + visual note, single-role `reviewer:`) and passes `ct.py validate` with zero errors/warnings and `ct.py replay-flow`.
- [x] 2.4 Update `Makefile` `build-plugin` to run the `ct-test-plan`/`ct-verify` rename `sed` across every `*.md` file in each skill folder, update `tools/test_ct.py` (`PlanSkill`, `GoldenPlans`, `SkillSplit`, `ReviseMode`, `SkillText`, `SkillFlags`, plugin/toolkit bundle tests) to cover the split skill layout and `quality_warnings`, and update `docs/skills.md`. Verify with `python3 -m unittest` on the updated test classes and `make build-plugin`.

## 3. Repeatable skill evaluation suite

- [x] 3.1 Create `evals/ct-test-plan/` with `README.md`, `scenarios.yaml`, `rubric.md`, and minimal self-contained addon/run fixtures under `evals/ct-test-plan/fixtures/` for the four benchmark scenarios (`feature-with-log`, `foundation-gate`, `multi-step-workflow`, `revise-after-run`). Verify all fixtures are valid and anonymized.
- [x] 3.2 Implement `evals/ct-test-plan/score.py` to score generated plans using `ct.py validate`, all warning functions, `replay-flow`, `lines`, step-breakdown metrics, auto-step ratio, and max sentence word count, and add unit tests for `score.py` in `tools/test_eval_score.py`. Verify by running `score.py` against `skills/ct-test-plan/*.yaml` and `tools/test_eval_score.py`.

## 4. Full integration verification

- [x] 4.1 Run `make test` and `make check` and verify all Lua and Python tests pass with zero regressions and `git diff --stat` confirms no files under `CheckThat/` were modified.

## Workflow follow-up

- Archive the change with `/opsx:archive` (no version bump or `CHANGELOG.md` entry, since no `CheckThat/` addon code changes).
- Run `make verify` before committing or pushing.
