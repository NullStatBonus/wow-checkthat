## Decisions

Keep build metadata separate from asynchronous results. Use synthetic event arguments because P9 records only counts. Reject fractional, negative or oversized counts before dispatch. Bound replay at 10,000 deliveries per event in a ten-second sample.

## Non-Goals

The 71427 item icon, tooltip, quest timing and CVar differences remain under #900. No evidence is promoted across builds.
