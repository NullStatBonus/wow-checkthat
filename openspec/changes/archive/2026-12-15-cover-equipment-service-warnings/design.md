## Context
Client builds differ in item payloads, chat alerts and corpse position updates.

## Goals
Use existing pending equipment and snapshot paths with the payloads each build declares.

## Decisions
Reuse refund eligibility and pending source identity. Keep external notices separate from transaction outcomes.

## Risks
Native priority for simultaneous refund and trade flags is unknown. The harness selects refund first.

## Non-Goals
Live calibration remains in #494. Broader catalog review stays in #877.
