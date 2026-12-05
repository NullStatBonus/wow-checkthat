## Why

Addons that use `CheckThat.OnRun` turn on test settings when a run starts and should give the player's settings back when it ends. The integration contract implies this (the bridge template calls `LeaveTestMode`) but never states it, so integrations differ: which end reasons restore, whether a second `start` after a reload overwrites the saved copy, and whether test settings a player turned on by hand survive. Only one test (CheckThat missing) is required. #365 asked for a plan step that sees the run end; a contract rule with `ct test` proof covers the need without a new plan revision.

## What Changes

- `docs/agent-integration.md` rises to doc 6: a rule "Test settings never outlive a run", test-settings `ct test` templates (each end reason, a reload in the run, login with no run open, login without CheckThat or without `OnRun`, hand-turned test settings). The bridge template passes `info.runId` to `EnterTestMode` and restores at login when CheckThat has no `OnRun`, and a doc 6 Upgrades row.
- `tools/ct.py` `CONTRACT` doc rises to 6, so `ct validate` and `ct doctor --tools` warn on a doc 5 stamp.
- `docs/debug-logging.md` and `docs/authoring-plans.md` state the same rule for people.
- No plan format, run format or addon change. #365 closes as replaced by this rule.

## Capabilities

### Modified Capabilities
- `test-plan-authoring`: the integration contract states when test settings end.

## Impact

Docs and `tools/ct.py` only: no addon code, no version bump. Integrated addons see a stamp warning until they apply doc 6.
