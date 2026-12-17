## Context

Classic Era and Forever share dropdown and layout code. The local UI loader has private popup, icon and secure dispatch state. Unconditional child guesses on the unsaved dialog lower confidence even for unrelated addons.

## Goals / Non-Goals

Connect existing state and control lifecycles. Keep native name approval, import decoding and raid filter rendering (#631), native secure effects and missing Era placement API (#700), and pre-load MarkSeen behavior (#752) out of scope.

## Decisions

Keep the harness popup registry, cursor and secure dispatcher authoritative in both profiles. Preserve nil for missing unsaved dialog controls. Use account stores and per-character layout snapshots scoped to each test group. Restore saved layouts in preset, account and character order. Retain live map records on same-character reload.

## Risks / Trade-offs

Account selection after a switch uses layout names. A removed or renamed layout can fall back to the default. Source-backed tests use fixtures for client-only validation.
