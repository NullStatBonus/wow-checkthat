## Context

The full calibration suite exercises client loader rules, including a deliberately missing file. It does not belong in an author installation. Background verdicts can also arrive between foreground actions.

## Goals / Non-Goals

The author recorder starts work on request. Research captures stay reproducible. The author and maintainer entry points share recording code. A completed run remains editable until explicitly ended.

Performance tuning of the offline runner (#499), Linux ARM64 (#998), attempt-level version attribution (#1001) and detection of pre-existing error filters (#1002) are outside this change. The catalog review remains separate (#877).

## Decisions

The build selects explicit probe files. Both clients retain the same SavedVariables name. Calibrated imports read the shared allowlists. Only the offline freeze test invokes the freeze helper in the author layout. The error log keeps one notice per interrupted step. A log snapshot can remember a known interruption even if the filter excludes that notice. This optional field uses the pending run revision 9. Optional fixture notes move outside the pending agent contract revision 9.

## Risks / Trade-offs

A mixed install can retain unused research files. Replace the addon folder while preserving saved variables. The player can still end an observation window explicitly. A run with no pending checks needs no extra action. Both manifests and extracted toolkit behavior have automated checks.
