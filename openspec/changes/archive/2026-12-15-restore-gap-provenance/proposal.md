# Restore per-observation provenance
## Why
The merged Forever gap bundle used the latest import build for 108 older readings (#494).
## What Changes
Restore sourceBuild, isolate historical regression fixtures, exclude stale static data and withhold live verification for mixed builds.
## Impact
Offline reports can show successful regression tests and incomplete provenance together. Current Forever item fields and trait answers require matching evidence or explicit fixtures.
