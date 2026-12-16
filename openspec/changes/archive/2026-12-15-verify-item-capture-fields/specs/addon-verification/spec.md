## ADDED Requirements

### Requirement: Verify item field completeness
Item calibration SHALL require nonnegative integer minimum level, bind type, price and expansion, a positive integer stack limit and an explicit reagent flag of zero or one. A present set ID SHALL be a positive integer. The Era 71313 item list SHALL match the bundled item IDs exactly.

#### Scenario: Missing false value
- **WHEN** an item lacks its reagent flag and the simulator returns false
- **THEN** verification and replay reject the missing observation

#### Scenario: Equal size with a different item
- **WHEN** an Era 71313 scan replaces one expected ID with a different ID
- **THEN** the importer and verifier reject the scan
