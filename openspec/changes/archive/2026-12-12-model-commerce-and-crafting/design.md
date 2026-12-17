## Context

The client censuses and Blizzard UI sources expose asynchronous order and auction flows. Era exposes a smaller API surface than Forever.

## Goals / Non-Goals

Cover #659 through #662. Server validation, commission delivery, native prices, timing and rendered tooltip scaling remain outside the models under #547.

## Decisions

Keep callback handles outside fixture snapshots. Deliver pages on advance. Route claimed recipes through the order state so ordinary bag crafting cannot spend the same reagents. Resolve tooltips from the same item and recipe records as the calling UI.

## Risks / Trade-offs

Inferred search order, eligibility and completion differ from server policy. Keep the limitations explicit.
