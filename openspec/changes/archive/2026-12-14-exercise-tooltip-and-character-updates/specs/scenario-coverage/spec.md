## ADDED Requirements

### Requirement: Inbound loot coverage
The observer SHALL distinguish explicit incoming loot notices from state-driven callbacks when calculating independent coverage.

#### Scenario: Event reached by a notice only
- **WHEN** only the incoming loot fixture reaches an event
- **THEN** the report includes it in inboundOnly and excludes its weight from withoutInboundShare
