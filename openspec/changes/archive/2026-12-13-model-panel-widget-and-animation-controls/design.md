## Context

Both clients provide shared UI scripts. Stock frames can appear lazily after the module installs.

## Goals / Non-Goals

Match observable state on both clients. Keep native animation rendering (#736), additional widget templates (#702), social frame gaps (#706), and live voice data (#652) outside this change.

## Decisions

Use existing virtual time and animation ownership. Suppress the guessed PlaySynced child on ordinary animation groups. Apply the caller's playback offset to the group clock. Bind widget managers and headsets when their stock frames become available.

## Risks / Trade-offs

Source comparisons share the fake renderer and clock. Tests compare event state and numeric progress. The missing Era tutorial text cannot establish what the live client draws.
