# Calibrate nested timers
## Why
On Era a timer scheduled inside OnUpdate observed zero ticks offline and one on the client (#494).
## What Changes
Match the measured level 9 counter order and compare saved timer observations with the bundled probe.
## Impact
Both supported clients. Preserve older levels and widget-only comparisons.
