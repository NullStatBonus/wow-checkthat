## ADDED Requirements

### Requirement: Social discovery and membership state

At level 9 the runner SHALL model club, voice and group search transitions using local records and preserve club identity across discovery and subscription queries.

#### Scenario: Accept a club invitation

- **WHEN** a player with a pending request receives and accepts an invitation in the fixture
- **THEN** club queries see one subscription and the invitation leaves the invitation list

#### Scenario: Evict a downloaded page

- **WHEN** an unfocused message page is flushed and requested again
- **THEN** the history can supply the same message identity
