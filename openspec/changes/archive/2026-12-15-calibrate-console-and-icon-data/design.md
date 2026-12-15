## Context
Both builds include full command and picker lists alongside older summaries. C3 records metadata without saving current CVar values.

## Goals
Verify all measured rows in the selected captures. Preserve the difference between one nil and zero results.

## Decisions
Index C3 flags on the existing console rows and check them with the original probe reader. Match C1 by command name. Select the largest complete picker for C2. Use synthetic C4 bytes and compare only recorded properties. Check P7 through the shipped sound path.

## Risks
Character icon lists differ. Flags cannot establish write access. A sound handle cannot establish audibility.

## Non-Goals
C8 remains outside calibration credit until the repeated kit and channel effects can be separated (#882). Wider calibration remains in #494.
