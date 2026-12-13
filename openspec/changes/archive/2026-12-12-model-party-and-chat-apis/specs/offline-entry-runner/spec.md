## ADDED Requirements

### Requirement: Combat history, party fixtures and reusable local source

Level 9 SHALL preserve injected combat history, resolve party queries from the current fixture and isolate optional source execution between runs.

#### Scenario: Consecutive entries
- **WHEN** two unfiltered combat payloads arrive in one simulated frame
- **THEN** both remain in history with their original tuple lengths

#### Scenario: Pending party request
- **WHEN** a fixture requires a party vote
- **THEN** the session cannot assume acceptance before the simulated response

#### Scenario: Cached local scripts
- **WHEN** two sandboxes use the same source index
- **THEN** compiled files can be reused without sharing the first run's globals or private addon state
