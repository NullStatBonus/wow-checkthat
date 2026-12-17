## Why
Offline selection calibration calls the U6 reader without an event. Treating that call as watch startup suppressed both clients' scene results.

## What changes
Send an explicit watch marker on the diagnostic path. Keep direct reads and actual target changes compatible.

## Impact
CTProbe selection reader and the focused regression test. No command or saved format changes.
