## ADDED Requirements

### Requirement: Shared player and group records

At level 9 the runner SHALL answer supported player, friend, party, guild and PvP queries from the current fixture and preserve measured idle responses.

#### Scenario: Selection survives removal of an earlier friend
- **WHEN** a test selects the second friend and removes the first
- **THEN** the selected index follows the remaining friend

#### Scenario: Repeated Who searches
- **WHEN** a test filters and sorts Who results and sends another query
- **THEN** the next search uses the original directory

#### Scenario: Group permissions
- **WHEN** a fixture supplies guild ranks, party leadership and battlefield eligibility
- **THEN** supported permission queries use those records without contacting the server
