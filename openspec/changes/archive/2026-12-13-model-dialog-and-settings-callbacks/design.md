## Context

Both clients share dialog definitions but override specific labels and callbacks. Combat history and settings controls also have client-specific paths.

## Goals / Non-Goals

Exercise user actions through stock controls. Leave native secure input and remaining dialogs (#743), server friend persistence (#602), anonymous settings callbacks (#623) and remaining log formatting (#694) outside this change.

## Decisions

Install missing callbacks only when the matching census placeholder remains. Share the decline delay between summon and party dialogs. Keep friend and account identifiers separate. Compare the same fixtures with and without local UI source.

## Risks / Trade-offs

Injected events and the virtual clock cannot establish live timing. Clearing an edit box simulates the visible result without proving secure execution.
