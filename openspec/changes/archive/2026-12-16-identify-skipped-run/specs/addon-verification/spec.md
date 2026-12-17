## ADDED Requirements

### Requirement: Distinguish an open skip from another matching run
For an explicit open skip and a separate matching observation of the same card on the census build, the guide SHALL identify the skipped card by title and direct the player to the original character.

#### Scenario: A passing run already exists
- **WHEN** a matching plan and version have a passed card and another open run skipped that card
- **THEN** the handoff directs the player to Past runs and the tracker without asking for a repeat of the passing run
