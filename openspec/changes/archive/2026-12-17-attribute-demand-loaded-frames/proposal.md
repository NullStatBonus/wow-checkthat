## Why

The current Forever census starts without PlayerChoiceFrame. Stock loading reports success, but the frame stays missing in the harness (#930).

## What Changes

Create the root on successful load, use the pinned mixin when available, and label conditional frame coverage. Correct event attribution for delayed spell data, power transitions and challenge retries. Preserve probes against earlier harness versions.

## Impact

Level 9 stock addon loading, coverage probes and regressions on both clients.
