## Why

Addon code can distinguish no results from one nil. Several level 9 queries returned a placeholder for measured misses (#932).

## What Changes

Preserve measured result counts for absent data and client-specific tuples. Exercise occupied and explicitly configured fixtures separately.

## Impact

Level 9 fake client, calibration tests and contract notes. No addon or plan format changes.
