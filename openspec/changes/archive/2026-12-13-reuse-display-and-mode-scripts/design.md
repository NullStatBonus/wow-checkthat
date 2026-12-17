## Context

The clients differ in their tooltip overrides. Forever has a UI mode manager that can use the existing roleset model.

## Goals / Non-Goals

Load the client scripts without duplicating their logic. Hardware performance, rendering and other gaps remain outside this change (#547).

## Decisions

Use the matching performance TOC for both clients. Limit splash, frame rate and mode scripts to Forever. Suppress menu registration only while evaluating splash and player choice scripts.

## Risks / Trade-offs

Loading scripts may affect other providers. Compare inventories against the prior tree and check registration with a synthetic handler.

Narration remains disabled pending consistent startup state (#761).
