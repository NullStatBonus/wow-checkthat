## Context
The RowCheck capture established that saved selection evidence can complete in the background. The separate tracker tests exercise rendering. The corpus needs to distinguish broken addon callbacks from working controls.

## Goals / Non-Goals
Exercise actual reporting with a hidden button, a replacement run and a reload. Keep tracker rendering in its existing tests.

## Decisions
Use the start callback table as the owner of a scheduled report. The replacement deliberately repeats the run ID so a guard based on that ID alone fails. Require a fresh update after replacement to detect a control that suppresses all reports. Use simulated load events for restoration and explicit injected bag updates for timers.

## Risks / Trade-offs
Six more isolated LuaJIT invocations increase verification time. Keep parallel execution bounded. Synchronize only the first worker batch in the overlap test so future case counts need no padding.
