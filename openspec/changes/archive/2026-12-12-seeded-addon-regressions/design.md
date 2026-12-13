## Context
Loading an addon cannot establish that its handlers work.
## Goals / Non-Goals
Exercise both simulated clients. Physical input and visible layout need live checks under #496. Real calibration remains under #494.
## Decisions
Copy the fixture and its dependency into a temporary AddOns directory. Change one unique expression per run. Require the clean named check and match the failure on the same scenario. Use ct test for trusted local addons without changing their files.
## Risks / Trade-offs
Extra Lua processes cost time. Filter each seeded run to its target. Source comparisons are optional and must identify skipped clients.
