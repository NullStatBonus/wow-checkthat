## Context
Census presence alone does not establish permission or service access.

## Goals
Observe requests without execution and preserve client-specific return shapes.

## Decisions
Reuse pinned bootstrap and popup functions. Separate request traces from outcomes and require explicit service fixtures.

## Risks
Historical roster callers and shared position tuples lack direct Era response samples. Keep attribution in the contract.

## Non-Goals
Further client service, event and stock loader gaps remain under #547, #545 and #753. No macro execution or live transactions.
