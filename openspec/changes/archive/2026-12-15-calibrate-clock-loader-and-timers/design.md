## Context
Both client captures agree on game and calendar minutes. The slot, callback and progress values for BREATH differ in both captures.

## Goals
Model these distinctions, preserve old timer inputs and replay the original companion addon files.

## Decisions
Use the virtual clock for game time and the current calendar. Accept separate session offsets. Keep a selected calendar month independent of the clock. Accept optional start event values on mirror rows. Check alpha at the measured byte step with a bounded rounding allowance for the recorded midpoint.

## Risks
One set of clock offsets cannot predict another session. A recorded timer snapshot cannot predict elapsed time.

## Non-Goals
Additional locales, hardware timing and broader client calibration remain under #494.
