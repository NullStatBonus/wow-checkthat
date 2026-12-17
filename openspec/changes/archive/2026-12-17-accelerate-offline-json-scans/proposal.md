## Why

Every isolated addon test worker scans both large JSON reference files and its own client data. Repeated Lua pattern matching adds CPU cost to each new process (#499).

## What Changes

Select byte scans in the offline harness for whitespace and string delimiters. Keep the existing decoder, input validation and process boundaries.

## Impact

The test harness opts in when it loads the codec. The game keeps native pattern matching. No format or public API changes.
