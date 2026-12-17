## Context

Era BuffFrame uses legacy indices. Forever uses inventory slots in PaperDollInfo and weapon slots in C_Spell. Multiple enchantments can share an ID in a fixture.

## Goals / Non-Goals

Preserve unrelated slots and enchantments. No simulation of protected input or timing.

## Decisions

Use the stock compatibility loader and CVar guard. Allow the corresponding stock getter when its PaperDollInfo dependency is installed and the original character getter remains in place. Pick by array position to avoid collisions. The alias isolation test uses an unresolved API after the profiler gained a provider.

## Risks / Trade-offs

Without source the Forever legacy cancellation global stays unresolved. Native namespace calls remain available.
