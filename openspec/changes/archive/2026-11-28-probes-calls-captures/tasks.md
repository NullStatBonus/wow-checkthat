## 1. Probes (#67)

- [x] 1.1 `Adapter.Env()`: `BindLocation` and `InCombat`, nil for a missing, raising, secret or wrong-type answer. Tests in `test_adapter`.
- [x] 1.2 `Plan.PROBES`, `Evidence.Probe`, `GAME_READ`, schema enum. Tests in `test_evidence` and `test_plan`, each read broken first.

## 2. Calls and captures (#225)

- [x] 2.1 `Plan.CheckAuto`: `call` on any step; `App.Begin` calls it once per attempt; `App.SelfCheck` covers every step with a call. Tests in `test_entry_api`.
- [x] 2.2 `capture` and `{name}`: `Evidence.Fill`, `Evidence.Captured`, `Run.Captures`, `Run.Verdict`, the debug line `step <id> captured <name>=<value>`. Tests in `test_evidence`, `test_run`, `test_app`, `test_plan`.
- [x] 2.3 Plan revision 4 and `formatRev` 8; `ct.py` validation, `PLAN_NEEDS`, `ct lines`; `replay_sv.lua`; `tests/replay.lua`. Tests in `tools/test_ct.py` and `test_replay`.

## 3. Docs and plan

- [x] 3.1 README, `docs/features.md`, `docs/authoring-plans.md`, `docs/contracts.md`, `docs/results-format.md`, `docs/test-plan.md`, `docs/listing.md`, CHANGELOG 1.1.0.
- [x] 3.2 `plans/checkthat-1.1-probes-captures.yaml` with `tests/replay/checkthat-1.1-probes-captures.lua`.
