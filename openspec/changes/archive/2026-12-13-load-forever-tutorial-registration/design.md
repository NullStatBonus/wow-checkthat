## Context
The tutorial manager calls AddPerksProgramTutorials outside the vendor gate. Two different CVars control the resulting watcher set.

## Goals / Non-Goals
Exercise registration and event cleanup without enabling the vendor, opening UI or starting tutorials on source load.

## Decisions
Reuse the tutorial sandbox and class factory. Scope vendor callbacks to a build-matched false capture. Preserve shared journal checks. Reuse packed bitfields for the captured empty account CVar.

## Risks / Trade-offs
The first-write encoding is simulated. Method inventory includes inherited class operations. It does not measure vendor behavior.
