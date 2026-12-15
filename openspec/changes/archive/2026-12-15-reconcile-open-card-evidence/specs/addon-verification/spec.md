## ADDED Requirements

### Requirement: Reconcile pending cards with independent observations

The handoff SHALL limit continuation to unresolved checks without an unopposed matching result. A current pending card with conflicting category or order data SHALL require review even when another run passes.

#### Scenario: Split finished and pending observations
- **WHEN** an open run includes a pending check already matched in a finished run and a second unresolved check
- **THEN** the guide lists only the second check for continuation

#### Scenario: A new probe arrives before a run closes
- **WHEN** all checks match in an open run on the simulator build and the probe reports a newer build
- **THEN** the guide requests the saved completion and withholds verification and repeat checks
