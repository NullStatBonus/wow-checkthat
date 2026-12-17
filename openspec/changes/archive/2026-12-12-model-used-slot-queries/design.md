## Context

The simulator already owns mutable inventory, action bars and vendor rows.

## Goals / Non-Goals

Cover used getters (#568, #569, #570). Extended payment simulation and live validation are outside these lookup tests.

## Decisions

Reuse current state on every read. Never cache answers by slot. Preserve the distinction between a missing row and a known zero cost.

## Risks / Trade-offs

Source usage establishes signatures, not live parity. Check both inventories and test slot replacement and absent values separately.
