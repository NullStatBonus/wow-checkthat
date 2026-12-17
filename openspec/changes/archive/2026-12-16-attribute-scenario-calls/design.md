## Decisions

Use a separate counter for each named scenario and merge into the existing file totals. Keep a single counter across reloads. Report only names and counts. Keep ordinary tests on the existing path. Attribute only unique results in the scenario summary.

The RowCheck pilot has only required tests and no separate offline block. Validate its measured counts across those scenarios against the client totals. Authors can have extra tests or offline blocks, so this equality applies only to the pilot.

## Non-Goals

No automatic live credit or change to confidence thresholds. The evidence does not include player data, call arguments or stack traces.
