## ADDED Requirements

### Requirement: Arrow callout acknowledgement trace
Level 9 SHALL capture chosen acknowledgement requests for explicitly supplied arrow callout IDs without changing game mode or inferring dismissal.

#### Scenario: Addon repeats a request
- **WHEN** the addon acknowledges a configured callout twice
- **THEN** both IDs appear in order in the current trace

#### Scenario: No matching ID
- **WHEN** an acknowledgement has the wrong arity or names an unconfigured ID
- **THEN** it remains unsupported and adds no request
