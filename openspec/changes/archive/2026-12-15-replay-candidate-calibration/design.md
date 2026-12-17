## Context
The calibration helper validates the build of each sample.

## Goals
Detect missing replays and mismatched behavior on either client.

## Decisions
Append client and sample labels to a temporary log during the focused suite. Require both a clean suite and every expected pair.

## Risks
Consumption identifies the sample group. Only the asserted fields have been checked.

## Non-Goals
No changes to publication or the in-game probe (#567).
