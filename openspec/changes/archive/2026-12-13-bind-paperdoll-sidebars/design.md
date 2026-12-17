## Context

Source tables retain identity across the named globals and numeric sidebar array. The census stores separate copies of each.

## Goals / Non-Goals

Reuse the stock callbacks and preserve existing providers. Leave packaged tab behavior unchanged.

## Decisions

Match a frontier after the assignment operator so a newline is valid and equality is excluded. After named providers load, require the actual source reference at each Camelot position. Replace a row only if all captured methods still have generated placeholders and the named providers came from Blizzard.

## Risks / Trade-offs

The scanner can discover other definitions. Compare both inventories and verify a mismatched row or custom provider blocks replacement.
