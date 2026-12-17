## ADDED Requirements

### Requirement: Guide complementary open runs independently
The guide SHALL keep pending cards and open matches separate by run and build when choosing a single run to finish. It SHALL NOT request closure to resolve missing evidence.

#### Scenario: Two characters have complementary passes
- **WHEN** either open run can cover all outstanding checks by finishing its pending cards
- **THEN** the guide lists the pending cards of a run with the fewest such cards
- **AND** neither open run receives completion credit from the other

#### Scenario: Incomplete save has no resumable card
- **WHEN** open matches remain unresolved and no pending card is available
- **THEN** the guide directs the player to check the tracker and collect again before starting another run
