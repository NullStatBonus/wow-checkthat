## Why
The loaded Forever aura UI declares a table key restriction. Addons could retain a secret key and still pass an explicit clean check.

## What Changes
Detect retained secret proxy keys on marked Forever tables at level 9. Keep the API defaulted.

## Impact
Only explicit clean checks in the offline runner can report the new failure. No game code changes.
