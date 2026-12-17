## Context

Only Forever provides the new social UI. Both clients expose the panel toggle and Battle.net block selection functions.

## Goals / Non-Goals

Exercise tab lifetime, selection and state changes without live accounts. Server delivery, protected input, rendering and timing calibration remain outside this batch (#547, #706).

## Decisions

Use the existing character model for optional social flags. Preserve false defaults and validate before replacement. Bind the stock social panel lazily and construct the Quick Join template when supported. A census child alone lacks its scroll and event bindings. Use existing simulated account and party state. Preserve supported source implementations and identify empty client extension points.

## Risks / Trade-offs

Controls depend on service-specific fixtures. Direct tests may supply timer or pointer state. Block deletion follows the existing simulated list selection convention and remains unmeasured (#611).
