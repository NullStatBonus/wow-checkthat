## Context
Issue #545 tracks callbacks reached through simulator actions on both clients.

## Goals
Expose encounter results and boss units to addon handlers. Deliver world, unit and threat changes from fixture state.

## Decisions
Use the existing encounter flag and common unit lookup. Require distinct boss GUIDs. Read threat changes after applying all unit updates. Require known indoor states and matching GUIDs for per-unit changes.

## Risks
A test supplies the encounter result and threat values. The simulator does not infer combat outcomes. Source contracts establish signatures only.

## Non-Goals
Production timing and combat log generation remain under #545 and #694.
