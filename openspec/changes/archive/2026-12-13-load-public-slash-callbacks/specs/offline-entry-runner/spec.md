## ADDED Requirements

### Requirement: Public slash callback resolution
Level 9 SHALL resolve reviewed public slash commands with captured aliases from successfully loaded stock files only when the existing provider is a census stub.

#### Scenario: Failed registration
- **WHEN** the registry fails or a command file fails after assigning a handler
- **THEN** no partial command from that file reaches the test

#### Scenario: Favorite pet command
- **WHEN** an offline test summons the only eligible favorite without arguments and dismisses it
- **THEN** the pet journal first reports the favorite and then no summoned pet
