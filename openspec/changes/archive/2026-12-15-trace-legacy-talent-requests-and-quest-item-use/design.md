## Context
Both censuses include these calls. Historical TalentUI passes separate IDs in tier order. WatchFrame uses a visible quest index.

## Goals
Expose incorrect IDs and duplicate item use without granting talents or sending game input.

## Decisions
Record talent requests only with an explicit snapshot. Require a supplied result for batch learning. Share the existing cooldown lookup and event.

## Risks
Request traces cannot prove cursor behavior or talent ownership.

## Non-Goals
Native permissions and service outcomes remain unverified under #547.
