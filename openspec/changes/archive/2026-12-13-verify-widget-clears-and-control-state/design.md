## Context
Generated method names cannot establish state ownership. A custom setter can maintain several slots. A returned XML child can remain accessible after its button stops using it.

## Goals / Non-Goals
Verify mutations through observable results across client builds and offline modes. Native rendering, live queues, actual reward delivery and full tutorial panels remain open under #547, #702 and #715. Widget provenance is tracked under #735.

## Decisions
Allow generic clears to claim behavior only with a matching setter slot. Keep script intrinsic dispatch and named texture references intact while dropping addon handlers and released parts. Share group playback state with SetPlaying and allow directly controlled children to keep independent clocks until group playback resets. Reject client hooks at manifest generation and installation.

## Risks / Trade-offs
Returning fog, slice and radial controls to initial getter values and preserving progress when resuming are model choices. Check live defaults before claiming exact fidelity. Explicit initialization keeps tutorial subscriptions out of unrelated runs.
