## Context
The UI already owns the dialogs. Its native dependencies need observable state transitions.

## Goals / Non-Goals
Exercise requests and local outcomes. Live exit timing, peer responses and protected actions remain outside the simulation. Mail swaps and refund lock replies still require evidence under #832.

## Decisions
Use player and request identity to invalidate stale healer timers. Stage bag changes before clearing the draft. Clear exit state before cancellation callbacks. Require explicit incoming duel state.

## Risks / Trade-offs
A single healer wave and a supplied destination model the scenario. Neither establishes live server timing. Forced exits must leave the harness running.
