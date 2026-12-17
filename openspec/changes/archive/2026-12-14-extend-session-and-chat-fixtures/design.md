## Context
Pinned signatures specify return types and payloads. Live timing is unknown.

## Goals
Exercise addon handlers with existing state and subscriptions.

## Decisions
Pass reload state before source evaluation. Reuse NPC and sound records. Require explicit inbound messages and the existing channel or prefix.

## Risks
Fixture timing and first-load semantics are assumptions. Keep incoming traffic separate from locally triggered channel lists.

## Non-Goals
Native targeting search, audible playback and server timing remain outside these fixtures (#547, #545).
