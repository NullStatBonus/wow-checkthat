## ADDED Requirements

### Requirement: Compare client interaction traces by build
Level 9 calibration SHALL compare event and binding query results including arity, cached tooltip lines and callbacks, and each captured reload session on its matching build.

#### Scenario: Non-unit event query
- **WHEN** an addon queries a registered lowercase event or an unknown name
- **THEN** the boolean result includes a second nil value

#### Scenario: Cached item link
- **WHEN** the probe sets the cached Hearthstone hyperlink
- **THEN** both clients show four lines and only Forever returns true and invokes the item processor

#### Scenario: Multiple saved sessions
- **WHEN** reload captures contain different starting counters
- **THEN** replay checks each transition and rejects a stale build on any reading
