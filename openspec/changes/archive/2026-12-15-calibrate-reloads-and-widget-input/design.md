## Context
H3 and H5 compare counters across reloads. W7 and W11 cover text and intrinsic regions. Legacy imports identify only the bundle build.

## Goals
Reproduce observed callback and widget behavior, keep prior measurements available and expose unresolved evidence.

## Decisions
Defer restoration until each owner loads. Carry untouched saved values across reloads. Use the existing XML parser and regenerate from both pins. Compare build components numerically. Reject stale row calibration and preserve historical widget comparisons without granting live verification. Category R entries require issue references and reasons, with no probe reader.

## Risks
Format 1 cannot prove the original build of an individual measurement. Comparing a legacy bundle does not prove a fresh run.

## Non-Goals
Exact glyph metrics, physical input and live state transitions remain under #494 and #545.
