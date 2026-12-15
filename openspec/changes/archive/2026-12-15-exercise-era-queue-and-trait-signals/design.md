## Context
Classic QueueStatusFrame and SharedTalentFrame consume shared engine signals. Era reports both finders disabled.

## Goals
Test callbacks independently of panels and local queue access.

## Decisions
Use a configured queue on Era. Reuse the trait purchase and commit providers. Compare explicit unlocked selections in the same group.

## Risks
The fixtures establish offline transitions only. Native timing is unmeasured.

## Non-Goals
No queue activation, automatic gameplay or UI replacement (#545, #753).
