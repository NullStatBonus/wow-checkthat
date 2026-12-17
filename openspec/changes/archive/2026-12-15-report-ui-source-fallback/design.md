## Context
Source preparation verifies a checkout. Each level 9 load can still fail to install its providers (#848).

## Goals
Identify a missing or empty installation during actual runs. Keep installed names separate from exercised behavior. Preserve runtime source error attribution without leaking arguments.

## Decisions
Count names tagged blizzard-ui after both passes on each load. Take the minimum across loads and test files. Expose zero as a warning and a confidence limitation, keeping normal assertions usable with packaged fallback. Omit counts when no source was requested.

## Risks
Installed names include empty hooks. The number can exceed the callable provider census. An exact hook check and a behavior assertion remain necessary.

## Non-Goals
No download during test execution, pin validation by provider count, or live claim (#848, #567).
