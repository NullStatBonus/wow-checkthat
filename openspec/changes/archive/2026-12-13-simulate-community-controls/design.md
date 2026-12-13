## Context

The census supplies named children but can omit scripts and callback registration. Both clients use the same list templates with some different dependencies.

## Goals / Non-Goals

Verify local state transitions, timing and selection. Live delivery, server permissions, protected dialogs and rendering remain outside this simulator change (#547, #706).

## Decisions

Bind controls on first access. Initialize the community list before parent selection. Share displayed invitations with the guild button. Model club ticket timestamps in microseconds and keep compatibility for existing Unix-second fixtures. Queue the finder callback on the virtual clock. Accept explicit locale choices without guessing installed language IDs.

## Risks / Trade-offs

Legacy time detection uses the server clock and timestamp magnitude. Local UI source may depend on unavailable labels. Keep fixture-only values out of the default client, and test the missing-locale branch.
