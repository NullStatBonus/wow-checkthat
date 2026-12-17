## Context

Both client tracks share UI helpers but differ in dependencies, frame ownership and callback behavior. Some UI source closures capture private globals before the fixture has installed its state.

## Goals / Non-Goals

Preserve client-specific state and errors in packaged and configured modes. Remaining client evidence stays in #681 and #749. Related work continues under #623, #627, #703, #704, #706, #713, #741 and #744. Native layout, server delivery and animation timing remain outside this change.

## Decisions

Use current fixture predicates for item matching and current frame locks for visibility. Preserve the stock Era item dependency failures separately from the loot toast fallback. Track grouped load completion and cancellation across immediate and queued callbacks. Keep a nil CVar write visible as an assumption. Use the coverage provider classification itself to decide which functions require an empty-body check.

## Risks / Trade-offs

A source error does not establish live behavior. Server messages and native input cannot be validated by callback dispatch alone. The coverage probe recognizes empty Lua bodies and does not establish that a nonempty function has the correct effect.
