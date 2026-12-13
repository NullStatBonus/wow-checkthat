## Context

The two commands filtered runs at different points. Filtering all open runs discarded evidence of failures.

## Goals / Non-Goals

Use the same comparison for both gates. Preserve old scores and player data.

## Decisions

A matching open attempt can corroborate a finished pass. It cannot supply a missing match. Keep stale samples separate and skip untouched pending steps in open runs. Reopened steps retain their evidence history. When calibration lags, compare with the observed build only for player guidance.

## Risks / Trade-offs

A previously accepted release can fail if its folder has damaged data. Restore the missing evidence before certifying. A stale sample cannot resolve a current conflict.
