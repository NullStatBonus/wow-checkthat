## Why
The harness installed global table helpers before wrapping their library counterparts. Tests could modify frozen tables through aliases. Unordered removal could overwrite a field before raising an error.

## What Changes
- Share guarded library functions with the global aliases at level 9.
- Check frozen identity before bulk removal, clearing or tail swaps.

## Impact
Level 9 offline tests only. Existing confidence classifications stay in place.
