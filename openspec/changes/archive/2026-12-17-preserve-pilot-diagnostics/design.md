# Design

## Context

The clean workflow and the injected fault can use the same assumed value. Rejection of the clean control hid the actual diagnostic.

## Goals / Non-Goals

Preserve the original handoff when only linked assumptions remain. Never grant verified credit for a fault that depends on defaults. No changes to toolkit seed rules or release policy (#567).

## Decisions

Check the expected failure first. Identify assumptions shared by the clean and failing tests. Permit the diagnostic guide only if every expected fault matches and no other blocker remains.

## Risks / Trade-offs

A new assumption in a mutant must block the guide. Test this boundary and keep the candidate gate unchanged.
