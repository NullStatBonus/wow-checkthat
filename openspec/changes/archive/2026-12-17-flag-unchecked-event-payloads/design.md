## Decisions
Use per-client event manifests and matching census enum types. Track delivery to the addon through the same handler attribution as eventSequence. Keep failed dispatches out of sequence credit but record an unsupported payload seen by a handler. Emit only the event name.

## Non-Goals
No new simulator triggers or inferred live payloads (#545). Do not validate nested structure members or enum ranges.
