## Context

Local Blizzard sources and addon usage can mask packaged regressions.

## Goals / Non-Goals

Detect lost coverage even on unused names. Behavioral parity needs separate checks (#497).

## Decisions

Use one probe for both checkouts and disable local UI source. Rank measured and modeled equally.
Use Python for the comparison because it reads both live Lua inventories. Static policy lacks those results.

## Risks / Trade-offs

Census removals require review. Changes to the probe must remain compatible with the base harness.
