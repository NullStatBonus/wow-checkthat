## Context
Both client pins separate public token requests from private dialog and outbound scripts. The quest log already supports acceptance of a pending offer.

## Goals
Keep private scripts isolated. Exercise changes in confirmation state and expiry with the simulation clock.

## Decisions
Use the client dialog code with private frame children and fixture data. Leave the inbound functions unavailable if the private scripts are missing. Replace pending offers with each quest snapshot and use the logged quest when an active row omits its level.

## Risks
Private formats are approximations. Native price and eligibility decisions remain unmeasured.

## Non-Goals
No transactions or secure client execution. Further inventory and event work stays in #547 and #545. Existing PvP validation failure stays in #850.
