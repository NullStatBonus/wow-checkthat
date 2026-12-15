## ADDED Requirements

### Requirement: Inert script requests and typed client replies
Level 9 SHALL record script and supported click binding requests without execution and deliver validated diagnostic, movement, minimap and service updates.

#### Scenario: A warning repeats
- **WHEN** two identical client warnings arrive
- **THEN** a registered listener receives both texts in order

#### Scenario: A service description arrives
- **WHEN** an open trainer refreshes the description of the selected spell
- **THEN** the selection follows that spell and the trainer description callback fires

#### Scenario: Talent failure inspection
- **WHEN** a Forever test clears supplied failure IDs
- **THEN** the list is empty and the configured talent lock remains unchanged
