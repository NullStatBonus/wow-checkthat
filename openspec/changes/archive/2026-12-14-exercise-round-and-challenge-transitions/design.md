## Context
Both clients expose pet battle event shapes. Only Forever provides keystone slotting. The captured Era challenge mode flag was false.
## Goals
Drive events from the same state the addon queries. Preserve client-specific namespaces and optional fixtures.
## Decisions
Treat pet selection and round results separately. Match challenge completion to the previous active run. Use the stock closure to refresh bag enumerators. Supply explicit progression, guild, roster, target and location data.
## Risks
Live availability, server actions and timing remain unverified.
## Non-Goals
The older boolean challengeMode event path is tracked by #859. Other inventory and event gaps stay under #547, #545 and #753.
