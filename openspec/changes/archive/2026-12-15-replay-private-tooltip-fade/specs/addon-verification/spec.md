## ADDED Requirements

### Requirement: Private tooltip fade and reuse
Forever level 9 SHALL preserve immediate visibility after a private tooltip fade request and hide it by the two-second sample unless reused.

#### Scenario: Tooltip is reused
- **WHEN** a tooltip is assigned another owner or shown again during its pending fade
- **THEN** the previous fade cannot hide the replacement
