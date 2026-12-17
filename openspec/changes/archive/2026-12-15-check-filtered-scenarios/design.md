## Decisions
The internal Lua result adds filteredScenarios in format 2 when an applicable test is excluded by name. Python combines registrations across test files for each client. Legacy skippedScenarios also includes tests for other clients, so it cannot prove duplication by itself.

## Non-Goals
No change to confidence thresholds or measurement attribution (#492).
