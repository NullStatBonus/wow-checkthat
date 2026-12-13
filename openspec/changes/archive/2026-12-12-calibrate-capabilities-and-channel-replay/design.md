## Context

Issues #547 and #740 use the two existing CTProbe inventories. Earlier display counts and channel list arity show why display and active indexes must remain separate.

## Goals / Non-Goals

Support observable channel behavior without inventing actual memberships. Full live channel lists, game mode order, account eligibility and server timing remain unverified under #740.

## Decisions

- Use names to reference joined channels in display order. Keep selection attached to a row across local ID swaps.
- Prefer explicit fixtures, then exact idle measurements, then chosen defaults. Only evaluate a fallback when needed so its provenance cannot contaminate the measured answer.
- Keep default membership empty. Report its use in addon code for active count and General local ID queries.
- Separate game rules from nameplate settings, voice connection from login, and finder support from membership.

## Risks / Trade-offs

Tests that implicitly relied on an empty channel list may lose HIGH confidence. They can specify an empty membership fixture. Default capability values are observations of these builds.
