## Why
The first dropdown initialization fired a spurious hide event. Nested texture keys inflated child counts. Existing cooldown assertions did not track changes in the live captures (#494).

## What Changes
Initialize the three stock lists hidden, exclude template placeholders from enumeration and replay W15 and S1.

## Impact
Level 9 addon tests and private candidate calibration on both clients.
