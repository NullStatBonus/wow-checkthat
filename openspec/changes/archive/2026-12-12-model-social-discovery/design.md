## Context

Both client censuses expose calls whose behavior depends on previous choices. Blizzard UI callers and generated documentation supply signatures.

## Goals / Non-Goals

Cover #651 through #654. Server moderation, real audio, ranking, network timing and live validation stay outside offline models under #547.

## Decisions

Separate fixture records from query caches and isolate each client run. Use one join operation for accepted invitations. Keep voice joins and simulated responses local.

## Risks / Trade-offs

Inferred filtering, privileges and event timing can differ from the live client. Document fixture assumptions.
