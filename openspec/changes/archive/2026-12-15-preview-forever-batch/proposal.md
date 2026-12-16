## Why

A reviewer needed separate invocations to check a complete private capture. Several tests use the same measurement, and a single test file may compare unrelated measurements.

## What changes

Replay all required Forever groups in parallel from one private save. Distinguish direct matches, static round trips and unresolved groups.

## Impact

Maintainer tooling only. The candidate gate remains separate.
