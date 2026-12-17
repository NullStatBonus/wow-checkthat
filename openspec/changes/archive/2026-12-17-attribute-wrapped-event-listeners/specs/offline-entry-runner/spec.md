## ADDED Requirements

### Requirement: Attribute wrapped event listeners
At level 9 the runner SHALL attribute event arguments and sequence evidence to addon callbacks reached through a registered secure wrapper.

#### Scenario: Nested listener wrappers
- **WHEN** an addon original or post-hook receives an event through nested secure wrappers
- **THEN** the runner audits the payload and credits the event once on successful dispatch

#### Scenario: Unreached hook or unrelated helper
- **WHEN** a test listener throws before an addon post-hook or calls an unrelated wrapped helper
- **THEN** neither the skipped hook nor the helper counts as an addon listener
