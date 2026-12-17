## Context
Probe sessions vary by build, client and character. A successful synthetic run cannot establish live timing.

## Goals
Exercise the recorded interfaces through the existing harness and real probe readers where possible.

## Decisions
Cache build-matched catalog data with the existing item observations. Preserve fixture precedence. Use measured counts to construct synthetic slots and channels. Compare stable fields only for maps and events. Apply the scanner to dynamic level 9 text chunks.

## Risks
Synthetic slots cannot identify a real item. Sparse array length and NaN spelling vary by Lua implementation. Test the allowed outcomes explicitly.

## Non-Goals
Live frequency, audio repeat attribution (#882), unobserved talent details and loadout serialization remain outside this calibration (#494). Collection counters and watchdog logs receive no simulation credit.
