## Context
The default local test target skips policy checks when the tool is absent. The archive check previously trusted top-level success flags and matching digests.

## Goals / Non-Goals
Require policy coverage during release and verify the distributed pilot. Keep publication decisions separate from live verification claims.

## Decisions
Use the existing Linux version and digest in one installation script. Check the decoded plan against the checkout and require matching scenario IDs, event sequences, defect outcomes and pending live steps. Clear only the three managed output files. Copy the current report before checking success and publish the guide and import only on success.

## Risks / Trade-offs
The release job now depends on the pinned policy download. A mismatch stops the job. This check runs trusted builds and guards against omissions and stale data. It cannot authenticate arbitrary untrusted archives.
