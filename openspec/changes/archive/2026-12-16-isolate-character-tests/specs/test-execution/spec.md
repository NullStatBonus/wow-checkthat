## ADDED Requirements

### Requirement: Schedule character tests without retaining discarded clients

The runner SHALL schedule independent character groups within its worker limit and retain the existing suite and test-name filters. The widget method cache SHALL release unreachable clients.

#### Scenario: Select a single case by the old path
- **WHEN** a developer passes the original character file path and a unique test name
- **THEN** one group reports the result and the other three report no match

#### Scenario: Discard widget state
- **WHEN** a cached getter closes over the last reference to the client
- **THEN** garbage collection can reclaim that client after the caller drops both references

### Requirement: Account for cached providers across harness instances

The runner SHALL exclude recording decoding by a cached provider from the addon script budget even when another harness instance created that provider.

#### Scenario: Resume counting after a cached provider returns
- **WHEN** a budgeted callback reads a recording through a provider from another harness instance
- **THEN** the decode can finish outside the limit and subsequent addon work still consumes the original budget
