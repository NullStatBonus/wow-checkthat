## Context

SharedXML and the game panels use private helpers and native methods. Some helpers bind during startup, before the harness installs character state.

## Goals / Non-Goals

Test state transitions through the existing client fixtures. Keep native model geometry (#643), server outcomes (#696 and #628), remaining bag actions (#703) and full inventory coverage (#547) open.

## Decisions

Reuse the active character for Era pan bounds and the existing model information area for UI camera data. Non-null vector defaults expose the correct method shape but remain defaults. Resolve table aliases after setup. Test keyed queue replacement and tie order on both clients. Route confirmation replies to the existing group state. Retain client-specific bag button lookup.

## Risks / Trade-offs

A recorded refresh does not verify pixels. Synchronous bag updates omit delayed item loads. A matching fixture ID cannot establish server membership or invitation delivery. Preserve those limits in the contracts.
