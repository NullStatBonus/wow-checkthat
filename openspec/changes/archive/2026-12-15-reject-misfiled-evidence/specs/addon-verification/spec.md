## ADDED Requirements
### Requirement: Reject misplaced or inconsistent evidence
Required drift evidence and addon verification SHALL reject a stored revision whose supplied identity disagrees with its collector path. A passing step SHALL agree with its latest attempt and all supplied claim and evidence markers.

#### Scenario: Older result renamed
- **WHEN** a revision is stored under a higher revision number than its contents declare
- **THEN** the mismatch counts as unreadable and blocks verification even with a readable fallback

#### Scenario: Unfinished retry
- **WHEN** an earlier pass is followed by an attempt without a verdict
- **THEN** the earlier pass cannot establish agreement or a complete run writer

#### Scenario: Contradictory claim
- **WHEN** an automatic step says pass but its attempt records an unverified evidence marker
- **THEN** the step remains unresolved
