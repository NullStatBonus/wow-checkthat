## Context
An audit of the existing event listener found seven short payloads per client (#847).

## Goals
Detect missing and extra arguments on every observed callback of a used name without another client run. Preserve receipt credit.

## Decisions
Count varargs inside the listener to retain trailing nil. Compare each callback with the client catalog before grouping duplicate mismatches. Use the existing chat shape and power provider. Capture callback values and test them outside error handlers.

## Risks
Argument counts cannot prove values or timing. Bag placement uses the observed slot transition. Random rolls use neutral chat metadata. The casting bar treats nil interruption as completion even though generated documentation requires that argument.

## Non-Goals
Live ordering and metadata calibration remain under #545 and #847.
