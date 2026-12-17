## Context
Stock PvP panels sort the list before displaying indexed rows. The native ranking rules are unknown.

## Goals
Exercise index changes without predicting server order.

## Decisions
Reuse stable quest sorting. Apply finite ranks only on Forever. Keep unranked catalogs unresolved.

## Risks
The fixture author must supply representative ranks.

## Non-Goals
Determining the native comparator remains under #547.
