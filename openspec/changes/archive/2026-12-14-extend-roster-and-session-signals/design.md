## Context
The pinned clients expose different roster and notification APIs.

## Goals
Support client-specific reads and preserve event arity.

## Decisions
Keep roster selection per team and use the existing craft catalog. Use incoming fixtures for bonus rolls. Advance the fixture clock for mission and research completion.

## Risks
Historical callers cannot prove current live timing. Keep results fixture-driven.

## Non-Goals
Other event, API and bootstrap gaps remain under #545, #547 and #753.
