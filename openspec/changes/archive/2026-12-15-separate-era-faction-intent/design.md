## Context
Both names are censused. Era has a result event but the pinned selection panel belongs to a different game type.

## Goals
Keep request and result independent on Era and retain the existing Forever transition.

## Decisions
Record a supplied eligible player's latest request until replacement or reload. Use the existing player snapshot event path for confirmation.

## Risks
The button IDs come from stock XML. Native eligibility and response timing are unmeasured.

## Non-Goals
Inventory reporting for request-only models is tracked in #874. Live calibration remains under #494.
