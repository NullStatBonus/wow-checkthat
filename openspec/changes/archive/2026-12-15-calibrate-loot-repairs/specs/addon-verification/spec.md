## ADDED Requirements
### Requirement: Replay loot and merchant observations
Candidate verification SHALL replay loot and repair observations for Era and Forever and require the non-repair merchant capture on Forever.
#### Scenario: Era auto-loot enabled
- **WHEN** a loot window opens with auto-loot enabled
- **THEN** the ready and opened events both carry true on Era
#### Scenario: Known quote
- **WHEN** a repair vendor quotes a total in copper
- **THEN** the quote survives insufficient funds and clears after repair or equipment replacement
#### Scenario: No price information
- **WHEN** the harness estimates a repair cost from the default rate
- **THEN** the confidence report identifies the chosen default
