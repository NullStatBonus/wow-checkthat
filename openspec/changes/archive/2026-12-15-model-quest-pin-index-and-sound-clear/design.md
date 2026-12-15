## Context
Each census supplies one of the two names. Stock UI uses related queries or playback.

## Goals
Keep raw map indices independent of collapsed headers and pending sounds independent of live handles.

## Decisions
Share the map list with GetQuestPOIs and the visible query. Clear only the current sound kit. Report unmatched calls as empty.

## Risks
Direct return and playback evidence is missing. Both successful paths limit confidence to PARTIAL.

## Non-Goals
Client ranking, additional returns and live sound timing remain unverified under #547.
