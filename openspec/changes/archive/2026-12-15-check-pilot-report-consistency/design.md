## Decisions
Use the producer's integer format constant. The pilot requires matching probe builds for live results and no probe for offline results. Neither can legitimately include the field that signals a different probe build. An event sequence requires explicit missing-event results. A verified scenario cannot carry a failed check.

## Non-Goals
No change to the report format or to the private evidence required for a live claim under #567.
