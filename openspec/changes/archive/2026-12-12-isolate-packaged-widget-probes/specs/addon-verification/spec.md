## ADDED Requirements

### Requirement: Isolate archive verification from optional UI sources
Both the packaged pilot and the packaged behavior check SHALL disable optional client UI trees without modifying the caller's environment.

#### Scenario: User settings and shell overrides
- **WHEN** one client has a configured source in the shell and another in a settings file
- **THEN** both archive checks use only the bundled simulator and independent source-backed tests can still use the configured trees
