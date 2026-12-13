## Context

The two clients share several control implementations. Both also expose abstract scroll methods that raise errors until overridden.

## Goals / Non-Goals

Close shared Level 9 gaps (#547). Native rendering, protected input and server outcomes remain separate evidence (#644, #701, #747).

## Decisions

Match source errors on the abstract receivers and preserve concrete overrides. Keep empty hooks uncredited. Derive button end widths by clamping the larger end before splitting space equally. Propagate only verified inherited callbacks to Forever panel buttons.

## Risks / Trade-offs

Coverage includes required-method errors. It cannot establish that a consumer supplies an implementation. Map tile loading, loot, cooldowns and text dimensions use fixtures.
