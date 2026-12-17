## Context
Both censuses include the catalog reads. Era finder access is disabled.
## Goals
Allow addon authors to test reward, encounter and random pool handling with supplied data.
## Decisions
Require catalogDetails on Era. Reuse the Forever reader functions. Keep the existing Era census stub test unchanged.
## Risks
The bar tuple and encounter texture are simulated. No live query samples are available.
## Non-Goals
No matchmaking, finder activation, reward grants or live default claims (#547).
