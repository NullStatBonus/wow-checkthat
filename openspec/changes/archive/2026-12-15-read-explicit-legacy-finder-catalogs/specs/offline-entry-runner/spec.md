## ADDED Requirements

### Requirement: Explicit scenario and flexible raid catalog queries
Level 9 SHALL read supplied scenario and flexible raid lists independently of each other and active queues.

#### Scenario: Known catalog
- **WHEN** a test supplies ordered dungeon IDs and optional best choices
- **THEN** scenario order, random scenario details, counts and best choices reflect their respective fixtures without changing queue state

#### Scenario: Missing catalog
- **WHEN** a test omits a list
- **THEN** its queries remain unresolved and leave caller tables unchanged
