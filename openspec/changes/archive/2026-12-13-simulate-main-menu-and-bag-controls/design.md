## Context

Stock controls interact with the simulator's event, bag and frame state. The source sandbox can have a different view of registered bags.

## Goals / Non-Goals

Keep control state observable in both modes. Rendering, protected input and live audio remain outside this inventory pass (#547).

## Decisions

Use client implementations when available. Keep the existing bag manager as the common owner of bag registrations and layout. Attach error methods to the stock message frame so addons can observe repeated messages by ID.

## Risks / Trade-offs

Menu callbacks and new event subscriptions can affect unrelated actions. Exercise nearby panel, inventory and event tests in both modes. Keep empty hooks separate from behavioral implementations.
