## Context
Forever exposes phase queries that Era lacks. A character can report eligibility while outside the phase.

## Goals
Keep model availability, census membership and live results separate. Verify callback behavior using the existing harness.

## Decisions
Join the union of census paths by category and name. Require the exact client build for live results. Retain the reviewed comparison category. Use the pinned bootstrap scripts and defer transfer outcomes to the fixture.

## Risks
Player state may change. A successful panel load proves neither feature access nor complete panel behavior. Transition timing remains simulated.

## Non-Goals
Live outcome calibration and unresolved client availability remain under #545 and #547.
