## ADDED Requirements

### Requirement: Level 9 state across mail, talents, factions and tracking
Level 9 SHALL resolve mail commands, specialization queries, reputation filters and navigation from their corresponding simulated state.

#### Scenario: A delayed inbox claim loses its original row
- **WHEN** the mailbox changes before completion
- **THEN** the old claim cannot transfer money or items from the replacement

#### Scenario: A bag cannot hold a mail attachment
- **WHEN** a simulated attachment claim fails for lack of space
- **THEN** the attachment remains in the inbox and the failure event identifies the item

#### Scenario: Specialization data is initialized
- **WHEN** the character cannot use the talent UI
- **THEN** the readiness query remains independent of UI eligibility

#### Scenario: Reputation visibility changes
- **WHEN** a filter hides a faction
- **THEN** selection and watching stay associated with the original faction

#### Scenario: A destination is selected
- **WHEN** the selected navigation target changes
- **THEN** other tracked content remains in the tracking list
