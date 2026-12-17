## Context

Both CTProbe U8 captures show four arguments for success. Client UnitDocumentation lists the additional interrupter GUID and optional bar ID.

## Goals / Non-Goals

Exercise non-channel casts supplied through the casting area. Live ordering and channel outcome semantics remain outside the evidence (#494).

## Decisions

Apply castResult in its own call. Validate before clearing, dispatch only the requested outcome followed by stop and preserve nil arguments. Replay the transition without dispatch during state restoration. Retain the old clear behavior.

## Risks / Trade-offs

Generated IDs repeat for the same spell. Tests distinguishing repeated casts should supply unique IDs. Event order is a simulator assumption.
