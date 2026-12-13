## ADDED Requirements

### Requirement: Panel failures and selection state

Level 9 SHALL report addon calls to failed local UI panel functions separately from successful empty returns and respect the selected store, encounter and appearance records.

#### Scenario: Panel function fails
- **WHEN** a late UI function invoked by an addon throws
- **THEN** the runner retains the zero-return fallback, records a UI source failure without arguments or error text, and prevents HIGH confidence

#### Scenario: Successful empty call
- **WHEN** a panel function successfully returns no values
- **THEN** it produces no failure evidence

#### Scenario: Failed local source needs investigation
- **WHEN** a recording suggestion or drift capture uses a failed UI source call
- **THEN** no player command is generated for that failure

#### Scenario: Loot record
- **WHEN** a loot record ID differs from the item ID
- **THEN** the journal preserves their distinct identities
