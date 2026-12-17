## Context

A separate copy of the live popup manager would see a different frame list. Replacing the census dialog table would also discard captured values.

## Goals / Non-Goals

Reuse the four harness frames, the existing event queue and the client-specific quest giver state. Native text metrics, protected editing, audio, automatic backdrop resize dispatch, arbitrary reserved slots, non-final popup removal and server-side suggestion ranking remain outside verification (#743). Remaining census gaps belong to #547.

## Decisions

Install the extra popup helpers at level 9. Parent-hidden dialogs tick independently of visible frame scripts. Resolve source definition files in TOC order, stage each file's fields and publish only matching callbacks over generated stubs. Keep the client table identity and scalar data. Restore the previous handlers when an extension fails. Retain the direct packaged implementations for generic choices and input when the source cannot supply them.

Chat tab labels use a separate identity from the built-in frame name. Backdrop regions use their actual texture color and dimensions. Adventure suggestions come from ordered fixture pages. A supplied offer disappears on acceptance.

## Risks / Trade-offs

Installed callbacks can reach missing dependencies. The late source wrapper reports runtime failures, and focused tests assert resulting state. Inventory counts indicate availability and cannot certify every callback branch.
