## Context
Pinned action buttons identify reticles by cast GUID. Casting bars distinguish staged and ordinary channels. Mail confirmation callbacks supply slot and acceptance.

## Goals
Preserve identity across target selection, action swaps and mail confirmation. Keep old fixtures usable.

## Decisions
Seed a queued ID on an active player cast. Select staged callbacks only for channels with stages. Derive grid and cursor events from cursor changes. Recheck the held item before attaching it. Reuse unit records and pet actions.

## Risks
Live queue timing, hover effects, refund transitions, grid order and which spells are available remain unmeasured.

## Non-Goals
Unverified pet training resets and broader engine timing remain under #547 and #545.
