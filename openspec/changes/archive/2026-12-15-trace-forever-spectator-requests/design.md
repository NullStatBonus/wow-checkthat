## Context
The Forever pin supplies call shapes through mode-specific UI. Both censuses include the names.

## Goals
Keep requests independent of server responses and test the slot zero fallback.

## Decisions
Use the existing explicit spectator flag. A fresh PvP snapshot supplies a target and clears the last request. Return a detached name record.

## Risks
Only the consumed target field is known. A successful request does not imply availability.

## Non-Goals
Era signatures, activation and live event payloads remain unresolved under #547 and #545.
