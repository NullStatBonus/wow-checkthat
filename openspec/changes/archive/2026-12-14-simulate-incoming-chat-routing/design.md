## Context
Issue #545 tracks simulator delivery. Existing chat routing, group state, line queries and prefix registration already supply the local behavior.

## Goals
Exercise inbound messages independently from outbound recording and direct event injection.

## Decisions
Accept structured packets through ctx.state. Resolve channels, sender roles and subscriptions from current state. Keep accepted lines in reload history without replaying delivery. Use the same listening addon to measure callbacks and report an additional share excluding inbound fixtures.

## Risks
Explicit fixtures assume server delivery. Chat metadata defaults and officer permissions are unmeasured.

## Non-Goals
Live networking and policy calibration remain outside this offline change under #545.
