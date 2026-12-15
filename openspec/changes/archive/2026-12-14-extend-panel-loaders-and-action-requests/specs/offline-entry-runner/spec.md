## ADDED Requirements

### Requirement: Separate progression entry points from panel availability
Level 9 SHALL load applicable Forever progression bootstrap scripts independently of the panel implementation.

#### Scenario: A progression panel cannot load
- **WHEN** an entry point requests an unavailable panel
- **THEN** no call reaches the missing panel and the fixture does not activate the service
