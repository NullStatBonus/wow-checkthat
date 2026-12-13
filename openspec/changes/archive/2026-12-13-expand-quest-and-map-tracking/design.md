## Context

The two client snapshots have different quest log and map implementations. The offline runner can load Blizzard UI source or run with the packaged simulator alone.

## Goals / Non-Goals

Model observable selection, callbacks and visible state. Exact rendering, server responses, remaining rewards and map providers stay outside this change (#547, #549, #701, #717, #728).

## Decisions

Use shared quest records for panels, objectives, campaign caches and map offers. Dispatch deferred updates through the runner. Bind only methods present on each client. Use verified parent identities for inherited behavior. Create known tooltip children explicitly so setup cannot register guessed fields against an addon.

## Risks / Trade-offs

Source callbacks may retain a private registry. Test target changes while a pin is visible and after it hides. Simulated time and layout do not establish live timing or pixel accuracy.
