## Why

The delayed reporting controls checked delivery of a constant. They could miss a stale value captured before a purchase settled (#495).

## What Changes

Report the balance when the timer fires. Pair this with a defect that reads the balance when it schedules the timer.

## Impact

The author and package checks now require 27 detected defects per client.
