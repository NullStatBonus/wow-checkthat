## Decisions

Keep rejected labels per runner invocation. Filter successful checks once after execution to preserve order and avoid repeated list scans. Keep the first uncaught failure diagnostic independent of this evidence.

## Non-Goals

No change to ordinary assertions, test selection or report formats.
