## Context

The level 9 character model already tracks items, money and offers. Some UI helpers and equipment set operations did not read or update that state.

## Goals / Non-Goals

Keep simulated state and visible values consistent across refresh and reuse. Native completion of trades and petitions, bank transfers, automatic panel setup and live ordering remain under #547, #703, #731 and #737.

## Decisions

Reserve each item once and validate the complete swap before writing. Keep the old completion response for incomplete fixtures. Use the same money type records for trade, mail and player frames. Preserve per-client registration and use the active colorblind setting for both display and formatter code.

## Risks / Trade-offs

A completion event alone cannot establish that an incomplete fixture equipped gear. Tests must inspect the worn and displaced items. Explicit handler calls do not verify the entire native event chain.
