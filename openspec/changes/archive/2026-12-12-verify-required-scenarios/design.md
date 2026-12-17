# Design
## Context
Authors already give scenarios IDs and assertion helpers descriptive labels.
## Goals / Non-Goals
Identify missing behavior even when clean loading earns HIGH. Measured parity belongs to #494 and seeded defects to #495.
## Decisions
Read JSON keyed by client, then scenario, then a nonempty list of expected assertion labels. Reject duplicate keys. Record successful named assertions on scenario tests. Keep simulation confidence separate from scenario completion. Do not infer checks from UI action counts.
## Risks / Trade-offs
An author can write a meaningless assertion. Use seeded failures to test sensitivity. Raw Lua assertions lack labels and remain available outside the gate.
