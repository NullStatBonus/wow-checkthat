## ADDED Requirements

### Requirement: Forever popup notifications
The level 9 harness SHALL reuse the selected callback registry for Forever popup events and preserve existing implementations.

#### Scenario: A dialog opens and closes
- **WHEN** a listener observes a Forever static popup
- **THEN** it receives the dialog after show handling and after hide cleanup in that order

### Requirement: Disabled guild actions
The inventory SHALL retain raw entries and defer guild actions only when the corresponding feature is measured disabled.

#### Scenario: Guild trade skills are disabled
- **WHEN** the client reports guild trade skills disabled
- **THEN** the active inventory excludes the six profession actions and retains recipe queries and roster reads

#### Scenario: Guild banking is disabled
- **WHEN** the client reports guild banking disabled
- **THEN** the active inventory excludes BuyGuildBankTab and retains bank reads
