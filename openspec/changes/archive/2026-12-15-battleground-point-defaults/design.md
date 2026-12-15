## Context
The historical WorldStateFrame code and API entry agree on the result order. The original UI disabled its scoring branch.

## Goals
Preserve the two positions and default attribution.

## Decisions
Add both signatures to the undocumented return manifest. Leave the simulator and user overrides unchanged.

## Risks
Zeroes are historical defaults. They do not establish either current client's score or support for the feature.

## Non-Goals
Current build calibration and active match behavior remain open in #494 and #547.
