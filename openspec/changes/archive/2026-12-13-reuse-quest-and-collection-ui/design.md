## Context

The named timer frame is lazy. TransmogShared runs its initializer before scenarios supply slot data.

## Goals / Non-Goals

Exercise stock callbacks against current state. Live rendering and remaining coverage work stay outside this batch under #547.

## Decisions

Use the late source loader and its isolated dialog registry. Bind timer events after frame creation. Resolve outfit names once in the existing inventory model. Refresh the active slot index on fixture replacement.

## Risks / Trade-offs

Reading a source definition does not prove its dependencies are available. Focused tests check timer expiry, slot removal and restoration, wardrobe counts, pet health and tutorial filters.
