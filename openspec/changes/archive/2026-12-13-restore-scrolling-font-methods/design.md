## Context

Era loads ScrollTemplates after the placeholder pass. Both clients have the same ordering for settings lists. The XML extractor already captures ScrollChild but the committed level 9 definitions lacked those children.

## Goals / Non-Goals

Use the existing XML path for the child hierarchy. Preserve earlier levels and existing measured and modeled providers.

## Decisions

Permit nonempty methods on late mixins to replace plain fake_defaults.lua entries. Select only records where regeneration adds the missing child and leaves every other field unchanged. Remove the hand-built EditBox. Check startup in the existing UI setup smoke test.

## Risks / Trade-offs

Template startup errors now stop setup. The source-free path retains fallback methods and uses the same refreshed child definitions.
