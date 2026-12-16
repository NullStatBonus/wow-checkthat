## Decisions
Use the existing environment loader and selected-client pin validator. Resolve the configured path before passing it to the probe. Never populate an invalid configured folder or create a second cache when the selected checkout is available.

## Non-Goals
No changes to provider classification, pin revisions, the addon integration rules or live verification credit.
