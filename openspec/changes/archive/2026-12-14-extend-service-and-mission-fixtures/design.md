## Context
Stock callers describe the data available to an addon. They cannot establish live feature access or server timing.
## Goals
Supply explicit account, identity, locale, quest, spell, guild and world state through the existing fixture APIs.
## Decisions
Retain account data in memory. Use the pinned name separators and supplied sort key bytes. Read spell targets from the current cast. Gate queries by client census. Notify listeners after a changed snapshot is installed. Use a synthetic census member in the alias test so new models cannot consume its stub.
## Risks
Simulated transitions cannot prove native timing, permissions or server decisions. Inactive UI paths stay inactive.
## Non-Goals
Remaining API, event and stock source work stays under #547, #545 and #753.
