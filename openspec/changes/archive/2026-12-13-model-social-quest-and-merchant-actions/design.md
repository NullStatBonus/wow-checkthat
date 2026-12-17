## Context

The source-backed harness can run Blizzard callbacks while the native calls under them remain stubs. These gaps affect both configurations.

## Goals / Non-Goals

Exercise merchant, quest and social outcomes on both active tracks (#547). Actual server decisions, account changes and presentation remain outside the simulator (#644, #701, #747).

## Decisions

Reserve token counts across all lines before mutating a purchase. Check the current offer and payment again when a queued purchase settles. A token slot consumed in full can hold the purchased item. Reuse the sale and buyback path for held stacks, including splits. Keep channel and friend mutations local to the character. Resolve quest answers from the active giver, log and task map.

## Risks / Trade-offs

The payment model assumes complete bundles and one destination slot. Missing cost details leave affordability unknown and block a simulated purchase. Friends of friends and channel invite acceptance need more state. Task map visibility follows active pins. These are modeled assumptions, not client measurements.
