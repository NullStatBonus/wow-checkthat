## ADDED Requirements

### Requirement: Identify chosen default answers
The level 9 confidence report SHALL identify tracked fixed fallback calls from addon code separately from typed defaults. An observed chosen default SHALL prevent HIGH confidence for that client without changing test assertions or the strict stub rule.

#### Scenario: Idle count
- **WHEN** an addon reads the assumed display channel count before and after a reload
- **THEN** the report lists its name once and a HIGH gate fails

#### Scenario: Replaced answer
- **WHEN** a mock or measured template answers instead of the fallback
- **THEN** the call adds no chosen default

#### Scenario: Test-only call
- **WHEN** a test reads an assumed value directly and the addon does not
- **THEN** the test call does not lower addon confidence
