## Context

CreateFromMixins copies methods when Lua evaluates the child declaration.

## Goals / Non-Goals

Restore the two checker parents. Keep the secure viewer file excluded and leave packaged behavior unchanged.

## Decisions

Move the viewer after shared settings in the late addon list. This preserves each stock anchor override and avoids copying methods into the harness.

## Risks / Trade-offs

A later viewer could affect other startup files. Compare both inventories and exercise settings registration and viewer layout.
