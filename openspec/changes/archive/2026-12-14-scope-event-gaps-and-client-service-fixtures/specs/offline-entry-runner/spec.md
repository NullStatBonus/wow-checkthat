## ADDED Requirements

### Requirement: Local service requests and account replies
Level 9 SHALL expose explicit client device, social and character fixtures and keep survey and party pose requests local.

#### Scenario: Location visibility changes
- **WHEN** the Forever account changes its recent allies location permission
- **THEN** the listener reads the committed setting during a zero-argument callback and repeated writes stay silent

#### Scenario: Ineligible party pose
- **WHEN** an extra action is requested for an unknown pose
- **THEN** the previous eligible request stays unchanged
