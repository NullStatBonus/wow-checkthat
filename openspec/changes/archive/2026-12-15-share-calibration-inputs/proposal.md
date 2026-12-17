## Why
Repeatedly decoding the complete probe bundle adds work to each test process. Some environments report no CPU count through nproc or sysctl even when getconf works.

## What Changes
Prepare probe input once per multi-wave run and let isolated workers read only the groups they exercise. Use getconf before falling back to two workers.

## Impact
Lua test execution and candidate calibration. No changes to addon code or recorded evidence.
