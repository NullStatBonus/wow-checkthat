## Context

Stage 2 issues #667 through #670 cover currencies, toys and heirlooms, quest logs and spell books.

## Goals / Non-Goals

Share state across related APIs on both clients. Server confirmation and remaining inventory work stay under #547.

## Decisions

Apply filters to indexed views. Resolve direct lookups by ID against the original records. Check transfer costs and caps before updating balances. Treat simulated transfers and upgrades as local changes.

## Risks / Trade-offs

Transfer rounding, ordering, eligibility and event timing are inferred. The inventory must keep these separate from measured calls.
