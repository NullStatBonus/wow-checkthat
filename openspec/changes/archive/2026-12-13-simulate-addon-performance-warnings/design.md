## Decisions
Replay the supplied engine result by value. Let Blizzard own combat deferral, per-type suppression and warning display. Defer its ticker until a message is supplied and cancel it on removal or reset. Use the active UI providers after the sandbox initializes. The addon list starts hidden per XML and reuses the row factory from its existing offline initialization.

## Non-Goals
No live thresholds, CPU measurement, telemetry submission or real addon changes. Track profiler behavior under #778 and remaining inventory under #547.
