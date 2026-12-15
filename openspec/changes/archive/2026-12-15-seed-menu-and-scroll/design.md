## Context
Actual UI callbacks and saved variables let the harness detect a faulty event binding and a one-row error.

## Goals
Fail on the incorrect callback or offset even when the menu opens or the selection survives.

## Decisions
Require two addon load events for the viewport and exactly one close callback for the dropdown. Change one expression in each temporary copy.

## Risks
Scroll offsets establish state. Only the player can confirm the label is readable.

## Non-Goals
Pixel verification stays in the guided pilot (#496).
