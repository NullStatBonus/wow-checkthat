## Context
A directory marker cannot establish build or provider availability.

## Goals
Verify each requested client independently from an installed skill.

## Decisions
Reuse the pinned checkout and level 9 inventory probe. Print the process setting and classify requested names. Keep packaged checks available.

## Risks
An available provider may never run during the test. Require assertions and separate runtime errors.

## Non-Goals
Per-run attribution remains tracked in #848 and runtime failures in #711.
