## Why
Correct scroll offset and text can coexist with a hidden or partly clipped row.

## What Changes
Require visible row bounds in both offline scenarios and verify the packaged pilot before execution.

## Impact
RowCheck tests and toolkit validation only. The existing live plan still checks rendered text.
