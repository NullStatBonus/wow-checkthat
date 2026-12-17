## Context

An independent interface 11509 consumer reads the first return for opposite teams after UPDATE_BATTLEFIELD_SCORE. The signature catalog identifies the second number as the maximum. The actual pair remains unmeasured.

## Goals / Non-Goals

Exercise close wins and shutouts using only supplied scores. Preserve the default without a matching score. Native validation, Forever adoption and unrelated APIs remain subject to #974.

## Decisions

Use the existing PvP snapshot and event. Keep both values on each team so neither is invented. Record the inference in the existing confidence warnings, the scenario and the modeled inventory. Keep inferred calls in the trace for later corroboration.

## Risks / Trade-offs

A caller establishes how the addon consumes values. It cannot tell whether the native function still returns useful scores. A conditional result cannot certify live behavior.
