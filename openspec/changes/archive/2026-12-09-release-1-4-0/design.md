# Design

## Context

See [proposal.md](proposal.md). CheckThat 1.4.0 delivers Priorities 1, 2, and 3 together in one coordinated minor release bumping `Plan.REV = 5`, `CheckThat.API_VERSION = 5`, and `CheckThat/CheckThat_*.toc` to `1.4.0`.

## Goals / Non-Goals

**Goals:**
- Complete the Plan UX & Automation arc (#441, #440, #442, #443, #444) so testers get checkboxes for 1–6 item `Do` and `Expect` lists, background steps settle seamlessly across the run, and `validate`/`replay-flow` catch steps that needlessly wait for a press.
- Close Forever secret-value and `IsVisible()` fidelity gaps (#476) and speed up offline testing with snapshot restore and `ct test --watch` (#475).
- Ship `Plan.REV = 5` read-only probes (#478) and `API_VERSION = 5` combat-aware `step.suite`, ephemeral snapshots, unified `SelfCheck`, and screenshot markers (#479).

**Non-Goals:**
- Event-capture assertions from live game events stay tracked in #66.
- Mid-step taint propagation and state-driver conditional simulation in the fake client stay tracked in #477.
- Linking `ct test` to `ct drift`, addon `ct mutate`, and `ct census-diff` stay tracked in #480.
- Live CTProbe measurement sessions stay tracked in #414, #416, #418, #419, #401, and #425.

## Decisions

### 1. Additive `Plan.REV = 5` and G7 schema compatibility
All schema changes in `schema/test-plan.schema.json` are strictly additive:
- Lowering `action.text` and `expect` list `minItems` from `2` to `1` (`Plan.LIST_MIN = 1`).
- Adding optional `expect` object items `{ text, proof: "check" | "player" }` (stripped to plain strings by `ct compile` before encoding so older readers and the in-game addon see plain string lists).
- Adding optional `background: true`, `suite: [...]`, `snapshot` assertion kind, and 9 new `Plan.PROBES` (`frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, `is-secure`).
- `tools/ct.py` stamps `needs: 5` whenever a plan uses any `Plan.REV = 5` feature so older CheckThat versions refuse cleanly.

### 2. Card checkboxes & background steps (#441, #444)
- `UI/Card.lua` reuses the existing checkbox widget pool for both `Do` (1–6 items) and `Expect` (1–6 items). Clicking a checkbox toggles only visual state and never calls `App.Record`.
- `Model/Run.lua` keeps `background: true` steps out of foreground navigation (current step skips background steps), arms them at `Run.New`/`JudgeAtStart`, evaluates all open background steps on every `AutoSettle` tick, and finalizes them on `EndRun`/`FinishRun` (`pass` for satisfied run-scoped absence checks, `unverified` for unmet positive checks).

### 3. Forever secret values, multi-return `secret()`, `IsVisible()`, and `ctx.slash` (#476)
- `Core/Adapter.lua` checks `secret()` across all return positions `2..n` in its guarded call helpers.
- `Model/Evidence.lua` guards `global-value` and `frame-shown` with `secret()`, and checks `f:IsVisible()` when available (falling back to `f:IsShown()`).
- `tests/fake_character.lua` creates a lightweight userdata/table secret proxy with metamethods that error on arithmetic/comparison (`__lt`, `__le`, `__add`, `__sub`, `__mul`, `__div`, `__concat`, `__eq`) and registers it in a weak-keyed table checked by `issecretvalue(v)`. On `forever-camelot` at level 9, `C_Secrets.HasSecretRestrictions()` returns `true` and `UnitHealth`/`UnitPower` return secret proxies (with an opt-out or helper for tests that explicitly set plain overrides).
- `tools/entry_runner.lua` updates `ctx.slash` to check `SlashCmdList[name]` directly (triggering `__index` metatables) alongside `pairs(SlashCmdList)`.

### 4. Offline snapshot restore & `ct test --watch` (#475)
- `tests/harness.lua` caches a clean post-`stubClient` snapshot of `_G` keys/values per `(client, level)` and provides a fast restore path that reverts added/modified globals while keeping real `_G` semantics (`pairs`, `next`, `rawget`, `issecurevariable`). `H.budgeted` only calls `jit.flush()` when a budgeted trace was actually entered or needed.
- `tools/ct.py` adds `--watch` (plus `--watch-interval` / `--once` for testing) to `ct test`, polling `.lua`/`.toc`/`.xml` mtimes in the addon and test directories and re-running on change.

### 5. `Plan.REV = 5` probes & `API_VERSION = 5` (`suite`, `Snapshot`, `SelfCheck`, screenshot markers) (#478, #479)
- `Core/Adapter.lua` exposes 9 read-only, `pcall` + `secret()`-guarded adapter methods; `Model/Evidence.lua` evaluates each probe cleanly with `nil` on unknown/secret data.
- `Model/Entries.lua` bumps `API_VERSION = 5` and adds `Suite` execution (frame-budgeted, pausing on `A.InCombat()`, running optional per-entry teardown) and bounded ephemeral `CheckThat.Snapshot(addon, key, tbl)` (in-memory only, never persisted to `CheckThatDB.runs`).
- `Model/App.lua` routes `App.SelfCheck` through `Evidence.Evaluate` and logs `[ct] screenshot-marker <stepId> <attempt>` when a `screenshot: true` step opens or records.

## Risks / Trade-offs

- **[Forever secret proxy breaking existing level 9 tests that do arithmetic on `UnitHealth`]** → Mitigation: run the full Lua suite immediately after modeling Forever secret proxies and update only tests that intentionally assert Forever secret behavior (leaving Era plain numbers).
- **[Strict #440/#442 checks failing existing `plans/*.yaml`]** → Mitigation: gate strict errors on `purpose` plans and audit/update shipped examples and `plans/` files that set `purpose`.
- **[OPA G7 schema check flagging `minItems` change]** → Mitigation: verify with `make gates` immediately after editing `schema/test-plan.schema.json`.
