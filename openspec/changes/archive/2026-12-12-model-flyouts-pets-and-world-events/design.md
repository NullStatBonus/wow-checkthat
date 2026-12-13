## Context

Inventory #547, pet state #586 and calibration #739 cover both builds. The Forever capture records the number of flyouts but omits the individual IDs.

## Goals / Non-Goals

Model observable state transitions and preserve existing data. Full live catalog IDs, native targeting, server travel, eligibility and exact timing remain unverified under #739.

## Decisions

- Use the idle count only without configured records. Explicitly empty catalogs have zero entries. Order configured IDs numerically.
- Retain stable capacity and clear a matching cursor on abandonment. Only charge supplied affordable prices.
- Compare expiry to the simulated clock. A summon reply clears the prompt while unit status retains the response.
- Recheck resurrection choices before changing health. Return copies of map and option records.

## Risks / Trade-offs

The capture cannot establish native flyout order or map refresh timing. State changes beyond measured idle answers are simulations.
