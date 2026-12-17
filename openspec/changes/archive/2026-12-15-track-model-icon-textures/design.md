## Context
Both pinned SimpleModel APIs require a FileAsset.
## Goals
Expose the current request independently of the call log.
## Decisions
Use the existing model state and reset the icon on source selection or clearing.
## Risks
The reset is a fixture convention. Native lifetime remains unmeasured.
## Non-Goals
Rendering and live verification remain outside the harness (#547).
