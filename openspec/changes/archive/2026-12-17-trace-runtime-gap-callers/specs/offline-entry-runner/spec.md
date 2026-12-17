## ADDED Requirements

### Requirement: Trace unresolved callers by client
A maintainer SHALL be able to trace level 9 tests against the matching pinned source and static inventory. A trace SHALL preserve test outcomes and omit arguments, stacks and absolute paths.

#### Scenario: Classify a gap hit
- **WHEN** a filtered name runs during a load, call or event
- **THEN** retain its first observed owner and relative source location when available for that phase on that build
- **AND** keep registration, injection, tests, dependencies and unknown callers separate from addon and stock executions

#### Scenario: Detect the aura map restriction
- **WHEN** an addon uses the Forever stock aura group and the frame map calls the partial table security provider
- **THEN** include that default in addon confidence even when tracing is off
- **AND** a test-only creation does not lower addon confidence

#### Scenario: Reject mismatched evidence
- **WHEN** the evidence disagrees with the build or the inventory, or selected tests fail or are missing
- **THEN** the maintainer command fails without publishing a successful trace
