## Why

A passing scenario could hide a failed required check by catching the error and passing another assertion with the same label (#922).

## What Changes

Exclude conflicting labels from scenario evidence in either order.

## Impact

Only opt-in scenario verification changes. Normal Lua error handling and test results stay compatible.
