## Why

A level 9 plan could report a passing JUnit suite even when a requested local source tree provided no functions.

## What Changes

Let authors opt into pinned source checks for offline plans. Report the checked revision and fail the source comparison on a fallback load.
