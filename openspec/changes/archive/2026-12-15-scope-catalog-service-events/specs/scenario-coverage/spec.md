## ADDED Requirements

### Requirement: Feature gate attribution for catalog actions
The inventory SHALL retain unobserved events in the catalog when a matching false service gate defers their implementation.

#### Scenario: Disabled Club Finder
- **WHEN** the client reports Club Finder disabled on the same build
- **THEN** application updates are deferred while availability changes and unknown names remain active

#### Scenario: Guild bank cash flow
- **WHEN** bank tab actions are disabled
- **THEN** the tab note update can be deferred while shared guild log events stay active
