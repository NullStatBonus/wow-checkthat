## ADDED Requirements

### Requirement: Fixture-backed auction and activity queries

The level 9 client SHALL resolve supported item, auction, damage, encounter, scenario and widget queries from the active fixture.

#### Scenario: Auction query completion

- **WHEN** an accepted auction request completes on a simulated frame
- **THEN** its event handler can read the matching results and the request throttle clears

#### Scenario: Fixture replacement

- **WHEN** a test replaces an activity snapshot
- **THEN** queries no longer expose records unique to the previous snapshot
