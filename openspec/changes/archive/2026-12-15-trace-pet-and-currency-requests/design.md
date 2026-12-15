## Context
The censuses establish availability. Signature evidence gives argument names only.

## Goals
Check outbound arguments without granting items, moving actions or inferring an accepted trade.

## Decisions
Reuse the open trade guard, player pet snapshot and transient cleanup. Require explicit opt-in and report matched calls as chosen. Unmatched calls retain empty-call reporting.

## Risks
Accepted input shapes are fixture conventions. The pet target stays opaque.

## Non-Goals
Actual client outcomes and currency getter tuples remain unknown (#547). Pet spellbook reads remain separate (#861).
