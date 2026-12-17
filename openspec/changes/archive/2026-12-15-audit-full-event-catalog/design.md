## Context
The fixture listens for all events. Weighting by usage alone hides callbacks outside the corpus.

## Goals
Expose coverage and payload defects for unused events without a second client run.

## Decisions
Parse the same rows with one vote per manifest name and with addon weights. Apply the same incoming and gate rules. Keep the existing report fields.

## Risks
The catalog includes registration-only names. Unobserved names require triage before modeling.

## Non-Goals
Provider triage stays in #877. Real-client verification stays in #494.
