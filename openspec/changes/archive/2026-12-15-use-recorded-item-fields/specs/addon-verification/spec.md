## ADDED Requirements

### Requirement: Recorded item query calibration
Level 9 SHALL use complete build-matched I6 data for bundled item records. Candidate verification SHALL compare minimum level, stack limit, vendor price, bind type, expansion ID, set ID and reagent status for every recorded item.

#### Scenario: Missing or mismatched build
- **WHEN** the item field observation does not match the active client build
- **THEN** the simulator leaves existing harvest values intact and verification cannot credit that observation

#### Scenario: Merchant price override
- **WHEN** a test supplies a vendor price of zero on a bag item with a positive recorded price
- **THEN** the simulated merchant refuses the sale and leaves the balance unchanged
