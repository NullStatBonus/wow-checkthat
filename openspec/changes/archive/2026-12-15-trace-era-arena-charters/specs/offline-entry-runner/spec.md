## ADDED Requirements

### Requirement: Era arena charter intent
Level 9 SHALL trace valid arena charter requests only at a configured Era team season registrar without granting service effects.

#### Scenario: Addon buys and submits a charter
- **WHEN** a purchase uses a priced button index and an owner submits a matching filled arena petition
- **THEN** the trace retains the name and arguments of each request in order without spending money or creating a team

#### Scenario: Guild petition
- **WHEN** the supplied petition is for a guild
- **THEN** neither arena call adds a request
