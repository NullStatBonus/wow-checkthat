## Context
W23 predates the Forever inventory build. The inventory checks an unparented Frame separately.

## Goals
Keep independent checks and report default use outside supported contexts.

## Decisions
Use the original W23 readings. Mark Forever modeled. Only the inventory comparison labels change. Use the current unit resource model for primary and secondary mana.

## Risks
Current live event timing and non-Frame Forever idle readings lack independent confirmation.

## Non-Goals
Raised frame levels remain under #860. Remaining event and API gaps stay with #545 and #547.
