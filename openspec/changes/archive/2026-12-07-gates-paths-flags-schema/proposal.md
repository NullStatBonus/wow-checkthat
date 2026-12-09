## Why

The second and third reviews of the change gates (#445) left three gaps in `tools/gates.py`: changed paths with non-ASCII bytes come back quoted and match no rule (#455), the temporary index drops the skip-worktree and intent-to-add flags so the stamp tree differs from what git records (#456), and the schema walk does not see a schema closed against new keys (#457).

## What Changes

- Read every path list with `git -z`.
- Keep the skip-worktree and intent-to-add flags on the temporary index.
- Report `tightened` when a schema that accepted anything (`true`, or an absent `additionalProperties` or `unevaluatedProperties`) now limits it. G7 blocks it like the other kinds.
- No addon code changes, so no version bump.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-gates`: G7 also blocks a schema that is closed against keys it accepted.

## Impact

`tools/gates.py`, `tools/test_gates.py`, `docs/maintaining.md`. Players see no change.
