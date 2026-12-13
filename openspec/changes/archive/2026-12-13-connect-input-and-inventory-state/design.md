## Context

The harness has a simulated clock, recorded client settings and an equipment destination check. The affected calls lack matching Lua providers.

## Goals / Non-Goals

Expose observable state transitions for the stock UI. Exclude hardware input, rendering and execution of macro text. Further live calibration and macro feedback stay under #768.

## Decisions

Accumulate camera motion on reads and changes. Settle elapsed motion before changing speed. Keep saved views within one run. Reuse equipment destination rules and the existing macro lookup.

## Risks / Trade-offs

Unrecorded presets use the initial zoom. Automatic cursor gating approximates hardware state. Flyout candidates are limited to equipped items and ordinary bags.
