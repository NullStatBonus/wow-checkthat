## Context

Direct handler tests are useful, but they cannot prove that a modeled action produces an event. A static name check establishes even less.

## Goals / Non-Goals

Identify immediate dispatch origin per required event. Keep live order and payload measurements under #494 and #66.

## Decisions

Pass the source into each dispatch so nested events and exceptions cannot leak a previous source. Use an event and source object for constrained entries. Preserve strings as unconstrained names. Keep the matched prefix and missing suffix without payloads. Distinguish catalog entries and lifecycle paths outside the headline coverage score.

## Risks / Trade-offs

Simulator setup also emits events. Count setup and later state changes separately and verify their effects with named assertions. Source alone does not prove which state change caused an event.
