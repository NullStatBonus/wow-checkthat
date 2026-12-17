## Context
Shared UI code can use the same namespace as a mode-specific panel.

## Goals
Test requests at the client boundary. Preserve shared providers and their coverage status.

## Decisions
Use explicit signer and sound fixtures, the stock spell display and exact game-mode paths. Require matching declarations and empty implementations before identifying hooks.

## Risks
A request gives no evidence of the server response. Mode-specific scope may change on a new build.

## Non-Goals
Further model, event and source gaps remain under #547, #545 and #753. No input automation or remote actions.
