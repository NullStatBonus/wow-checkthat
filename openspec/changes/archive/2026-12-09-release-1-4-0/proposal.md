# Proposal

## Why

CheckThat 1.3.1 still forces testers to manually verify UI layout, tooltips, CVars, and taint, leaves single-item `Do` and `Expect` lines without checkboxes, cannot run background steps or combat-aware entry suites, has Forever secret-value and `IsVisible()` fidelity gaps, and rebuilds `_G` from scratch on every `ct test` run. Delivering Priorities 1, 2, and 3 together in CheckThat 1.4.0 (`Plan.REV = 5`, `API_VERSION = 5`) resolves #441, #440, #442, #443, #444, #475, #476, #478, and #479 in one coordinated minor release.

## What Changes

- **Plan UX, Card Checkboxes & Background Steps (#441, #440, #442, #443, #444):**
  - Accept 1-item lists in `action.text` and `expect` (`Plan.LIST_MIN = 1`), and render checkboxes on the Card for both `Do` lists (1–6 items) and `Expect` lists (1–6 items); ticks never record a result.
  - Add `background: true` on `auto: true` steps (`Plan.REV = 5`), armed at run start, settled on every tick in any order without stopping the card, and finalized at run end.
  - Add optional per-Expect `proof: check | player` metadata (stripped at compile time) and enforce #440/#442/#443 checks in `ct.py validate` and `ct.py replay-flow` (flagging manual steps whose required assertions are already met).
- **Offline Speed & Forever Fidelity (#475, #476):**
  - Guard all return positions (`2..n`) in `Adapter.lua` with `secret()`; guard `global-value` and `frame-shown` in `Evidence.lua` with `secret()` and check `IsVisible()` (falling back to `IsShown()`).
  - Model Forever `C_Secrets.HasSecretRestrictions()` and secret-value proxies for `UnitHealth`/`UnitPower` in the fake client, and align `ctx.slash` in `tools/entry_runner.lua` with `Adapter.SlashOwner`'s metatable `__index` proxy lookup.
  - Speed up `tests/harness.lua` via post-`stubClient` snapshot restore per `(client, level)` and scoped `jit.flush()` in `H.budgeted`, and add `ct test --watch` in `tools/ct.py`.
- **Companion Probes (`Plan.REV = 5`) & `step.suite` / Unified `SelfCheck` (`API_VERSION = 5`) (#478, #479):**
  - Add 9 `secret()`-guarded read-only probes (`frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, `is-secure`) to `Adapter.lua`, `Plan.lua`, `Evidence.lua`, `schema/test-plan.schema.json`, and `tools/ct.py`.
  - Bump `CheckThat.API_VERSION = 5`: add combat-aware opt-in `suite` batch calls, bounded ephemeral `CheckThat.Snapshot` assertions, unified `App.SelfCheck` using `Evidence.Evaluate`, and deterministic screenshot-marker log lines for `screenshot: true` steps.
- **Release 1.4.0:** Bump both TOCs to `1.4.0`, update `docs/agent-integration.md` (`doc: 8`, `checkthat: 1.4.0`, `api: 5`, `plan_revision: 5`), `CHANGELOG.md`, and supporting docs.

## Capabilities

### New Capabilities
- *(none)*

### Modified Capabilities
- `test-plan-format`: Add 1-item `Do`/`Expect` lists, `background: true`, `Plan.REV = 5` read-only probes, `suite`, `snapshot` assertions, and per-Expect `proof` + #440/#442/#443 validation/replay checks.
- `test-runner-ux`: Render Card checkboxes for 1–6 item `Do` lists and `Expect` lists, and skip background steps in Card navigation while showing background progress.
- `run-lifecycle`: Arm, tick-settle, and end-finalize `background: true` steps, log screenshot markers for `screenshot: true` steps, and unify `SelfCheck` with `Evidence`.
- `offline-entry-runner`: Model Forever secret values and `C_Secrets`, align `ctx.slash` proxy lookup, add post-`stubClient` snapshot restore and scoped `jit.flush()`, and add `ct test --watch`.
- `entry-calls`: Bump `API_VERSION = 5` with combat-aware opt-in `step.suite` batch execution and bounded ephemeral `CheckThat.Snapshot` assertions.

## Impact

- **Addon (`CheckThat/`):** `Core/Adapter.lua`, `Core/Addon.lua`, `Model/Plan.lua`, `Model/Evidence.lua`, `Model/Run.lua`, `Model/App.lua`, `Model/Entries.lua`, `Model/Facts.lua`, `UI/Card.lua`, `Locales/enUS.lua`, `CheckThat_Vanilla.toc`, `CheckThat_Camelot.toc`.
- **Tools & Harness:** `tools/ct.py`, `tools/entry_runner.lua`, `tools/addon_test.lua`, `tests/harness.lua`, `tests/fake_character.lua`, `tests/replay_plan.lua`, `schema/test-plan.schema.json`.
- **Docs & Tests:** `docs/agent-integration.md`, `docs/authoring-plans.md`, `docs/features.md`, `docs/test-plan.md`, `docs/listing.md`, `CHANGELOG.md`, `skills/ct-test-plan/schema-cheatsheet.md`, Lua & Python test suites.
