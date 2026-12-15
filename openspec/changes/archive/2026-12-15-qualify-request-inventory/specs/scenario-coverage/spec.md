## ADDED Requirements

### Requirement: Reviewed request and outcome evidence
The inventory SHALL distinguish reviewed request-only providers from simulated outcomes per client without changing coverage classes, census totals or observed live results.

#### Scenario: Finder request has different outcomes
- **WHEN** Era records a join request and Forever simulates the queue
- **THEN** both remain modeled and the revision report identifies the distinct scopes

#### Scenario: Provider no longer matches
- **WHEN** a reviewed function uses a different provider
- **THEN** its previous scope is absent from the inventory and scope totals

#### Scenario: Addon requests an Era join
- **WHEN** an addon records a batch or single dungeon request
- **THEN** the confidence report attributes the chosen call to the addon and cannot grant HIGH from the request
