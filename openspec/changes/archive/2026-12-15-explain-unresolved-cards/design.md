## Context
The same missing status can require different actions (#566).

## Goals
Explain unresolved steps without exposing saved text or changing strict decisions.

## Decisions
Project only the known plan category, selection state, recognized verdict, revision, numeric build, retry, finished and plan and version match flags. Keep multiple observations separate. Only current open retries can prompt a return to the card.

## Risks
Older exports can omit category selections. Report null for unknown values. Stale evidence may explain a gap but cannot establish a pass.

## Non-Goals
No raw evidence in release summaries or changes to release policy (#567).
