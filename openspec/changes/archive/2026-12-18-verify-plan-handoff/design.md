# Design

## Context

CheckThat already validates plans, rehearses the runner, exercises named addon scenarios and checks seeded faults. A successful rehearsal alone cannot certify the addon. The existing plan format carries no route.

## Goals / Non-Goals

Prioritize small repeatable foundation checks against the actual addon. Let feature checks extend them. Preserve the client, addon and attempt boundaries. Never claim a live result from an offline check. No runtime change, movement automation, network delivery or new import format. The remaining client observations stay under #1004.

## Decisions

- Add an opt-in author command and per-plan review data outside the import. Require exact step IDs and explicit context. Flag returns across different cards as well as repeated setup. Never change order silently. Preserve declared dependencies and captures.
- Separate strict compilation and replay from actual addon scenarios, named assertions and negative controls. Run checks afresh. Block ready status on missing, weak or stale proof and name the affected card. Leave true player observations visible.
- Preserve legacy commands. Reuse the scoring and verification rules instead of introducing a second confidence scale. Check plans independently per applicable client and review the combined route in import order.

## Risks / Trade-offs

Route decisions depend on author-supplied context. Require explanations for repeats and check the examples in CI. A human still verifies the route against the world. Only execute trusted addon Lua and test files.
