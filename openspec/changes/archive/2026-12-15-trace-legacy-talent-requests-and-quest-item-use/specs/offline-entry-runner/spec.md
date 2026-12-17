## ADDED Requirements

### Requirement: Preserve optional legacy talent intent
Level 9 SHALL capture ordered talent requests with explicit legacy action fixtures and preserve learned ranks and cursor state.

#### Scenario: Reject a batch
- **WHEN** an addon submits multiple talent IDs with a false learning result
- **THEN** the trace preserves the supplied order and the call returns false

### Requirement: Apply visible quest item cooldowns on both clients
Level 9 SHALL start a configured item cooldown for an eligible visible quest row.

#### Scenario: Repeat use before expiry
- **WHEN** the same item is used during its active cooldown
- **THEN** the start time stays unchanged and no additional cooldown event fires
