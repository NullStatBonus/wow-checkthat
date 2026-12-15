## Context
Both censuses contain a legacy count query. Neither supplies its result.

## Goals
Drive counts, label reads and submitted ranks from the same list.

## Decisions
Require an explicit shared scale. Validate labels before committing player state. Reuse the existing zero-based reply validator.

## Risks
Report the count as chosen because the legacy signature gives no return information.

## Non-Goals
Native survey availability and observed count semantics remain unverified (#547).
