## Why
The freeze audit skips all fields on weak tables. Addons can overwrite retained entries without a diagnostic.

## What Changes
Preserve weak modes on the shallow snapshot and check surviving fields.

## Impact
Explicit level 9 clean checks on both clients.
