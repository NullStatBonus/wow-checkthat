## Why
The Release workflow could publish a toolkit that failed CI's pinned UI comparison (#967).

## What Changes
Run the same comparison against the release ZIP and retain the report.

## Impact
Toolkit and plugin publication depend on both offline modes. Tag pushes retain independent game addon publication.
