## ADDED Requirements

### Requirement: Reconcile pilot scenario calls

Author verification SHALL include available scenario call details. Candidate verification SHALL reject a RowCheck summary whose clean controls conflict with the scenario details.

#### Scenario: Inconsistent client summary

- **WHEN** a RowCheck scenario reports a simulated default or its measured calls disagree with client totals
- **THEN** the candidate checker withholds the claim
