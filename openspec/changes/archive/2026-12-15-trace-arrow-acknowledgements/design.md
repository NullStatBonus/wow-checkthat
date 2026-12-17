## Context
A historical Classic close button and the gated Forever panel pass a single callout ID.

## Goals
Test outbound acknowledgement requests without loading a disabled panel.

## Decisions
Copy an explicit ID set. Preserve repeated requests and count accepted calls as chosen. Require a new fixture to reset the trace.

## Risks
The numeric ID domain is a fixture convention. Neither client has a measured acknowledgement.

## Non-Goals
Display, dismissal and the native HideCallout signature remain under #547.
