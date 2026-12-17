## Context
Classic bid and buyout dialogs share PlaceAuctionBid. CTProbe excludes protected transactions.

## Goals
Expose the row and amount requested without performing a purchase.

## Decisions
Use the existing visible page. Require an open auction house, valid index and positive integer copper. Clear the record on close.

## Risks
A request can be rejected by the client or server.

## Non-Goals
Hardware authorization and server outcomes remain unverified under #547. Baseline CTProbe initialization and pinned Forever handler failures are tracked in #867 and #868.
