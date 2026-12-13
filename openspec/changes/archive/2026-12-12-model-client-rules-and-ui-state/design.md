## Context

Stage 2 issues #671 through #674 cover rules, gamepads, traits, widgets, chat and Battle.net.

## Goals / Non-Goals

Keep local transitions and measured responses separate. Live evidence and remaining inventory stay under #547. Keep the clean Forever census until a replacement passes the loaded-addon check in #519.

## Decisions

Normalize named rules to their client enum keys. Keep gamepad configuration edits separate from applied mappings. Stage trait purchases before commit. Dispatch widgets by visualization and unit. Resolve messages and accounts through fixture IDs.

## Risks / Trade-offs

Native controller behavior, realm access, server validation and event timing remain inferred.
