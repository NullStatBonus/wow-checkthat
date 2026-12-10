# Tasks

## 1. Priority 1: Plan UX, Card Checkboxes, Background Steps & Auto Enforcement (#441, #440, #442, #443, #444)

- [x] 1.1 (#441) Lower `Plan.LIST_MIN` to `1` in `CheckThat/Model/Plan.lua` and `schema/test-plan.schema.json` (stamping `needs: 5`), update `CheckThat/UI/Card.lua` to render checkboxes for 1–6 item `Do` and `Expect` lists without recording results on tick, and add unit tests in `tests/test_plan.lua`, `tests/test_card.lua`, and `tools/test_ct.py`.
- [x] 1.2 (#444) Add `background: true` step support in `Plan.lua` (`Plan.REV = 5`), `Run.lua` (arm at start, settle on tick, finalize at run end), `App.lua`, `Card.lua` (skip in navigation), `schema/test-plan.schema.json`, and `tools/ct.py`, with unit tests in `tests/test_run.lua`, `tests/test_plan.lua`, `tests/test_card.lua`, and `tools/test_ct.py`.
- [x] 1.3 (#440, #442, #443) Add optional per-Expect `proof: check | player` metadata (stripped on `ct compile`), add `validate` checks for `proof: check` manual steps and `replay-flow` / `tests/replay_plan.lua` failure when a manual step's required assertions are already met on `purpose` plans, and add tests in `tools/test_ct.py`.

## 2. Priority 2: Forever Fidelity & Offline Speed (#476, #475)

- [x] 2.1 (#476) Guard all return positions (`2..n`) in `CheckThat/Core/Adapter.lua` with `secret()`, guard `global-value` and `frame-shown` in `CheckThat/Model/Evidence.lua` with `secret()` and use `IsVisible()` (fallback `IsShown()`), align `ctx.slash` in `tools/entry_runner.lua` with `SlashCmdList` metatable `__index`, and model Forever `C_Secrets.HasSecretRestrictions()` + `UnitHealth`/`UnitPower` secret proxies in `tests/fake_character.lua`, with unit tests in `tests/test_adapter.lua`, `tests/test_evidence.lua`, and `tests/test_level9_character.lua`.
- [x] 2.2 (#475) Add post-`stubClient` snapshot restore per `(client, level)` and scoped `jit.flush()` in `tests/harness.lua`, add `ct test --watch` in `tools/ct.py`, and verify with `tests/test_harness.lua` and `tools/test_ct.py`.

## 3. Priority 3: `Plan.REV = 5` Probes & `API_VERSION = 5` Suite / Snapshot / SelfCheck (#478, #479)

- [x] 3.1 (#478) Add the 9 `secret()`-guarded read-only probes (`frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, `is-secure`) to `Adapter.lua`, `Plan.lua` (`Plan.REV = 5`), `Evidence.lua`, `schema/test-plan.schema.json`, and `tools/ct.py` (`PLAN_NEEDS`), with unit tests in `tests/test_evidence.lua`, `tests/test_plan.lua`, and `tools/test_ct.py`.
- [x] 3.2 (#479) Bump `API_VERSION = 5`, add combat-aware opt-in `step.suite` batch execution and bounded ephemeral `CheckThat.Snapshot` / `snapshot` assertions in `Entries.lua`, `Plan.lua`, `Evidence.lua`, `Run.lua`, `App.lua`, `schema/test-plan.schema.json`, and `tools/ct.py`, unify `App.SelfCheck` with `Evidence.Evaluate`, and log `[ct] screenshot-marker <stepId> <attempt>` for `screenshot: true` steps, with unit tests in `tests/test_entries.lua`, `tests/test_selfcheck.lua`, `tests/test_run.lua`, and `tests/test_combat.lua`.

## 4. Release 1.4.0 Docs, Contract, Version Bump & Verification

- [x] 4.1 Bump `CheckThat/CheckThat_Vanilla.toc` and `CheckThat/CheckThat_Camelot.toc` to `1.4.0`, update `docs/agent-integration.md` (`doc: 8`, `checkthat: 1.4.0`, `api: 5`, `plan_revision: 5`), `CHANGELOG.md` (`## 1.4.0`), `docs/authoring-plans.md`, `docs/features.md`, `docs/test-plan.md`, `docs/listing.md`, and `skills/ct-test-plan/schema-cheatsheet.md`.
- [x] 4.2 Archive `release-1-4-0`, run `make verify` (all Lua tests, Python tests, OPA change gates, and `make check`), commit, push, open PR, and verify all CI checks pass.
