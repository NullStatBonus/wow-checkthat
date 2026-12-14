## ADDED Requirements

### Requirement: Source-backed auction and social interactions

The level 9 client SHALL reflect auction and social actions in local state and keep verified empty overrides separate from modeled behavior.

#### Scenario: Sort and page on Era

- **WHEN** a browse query selects a page after sorting
- **THEN** the client sorts filtered results before selecting rows and keeps owner and bidder views independent

#### Scenario: Request a group on Forever

- **WHEN** a test requests to join a known group
- **THEN** the group records the roles and returns its configured result without changing membership

#### Scenario: Reopen a quest on Forever

- **WHEN** the tracker reopens an auto-accepted area offer
- **THEN** the dialog no longer reports an area trigger and acknowledgement closes it without adding a second log entry

#### Scenario: Review an intentional override

- **WHEN** the installed empty body matches its reviewed source declaration and comment
- **THEN** it remains a default and receives no modeled coverage credit
