## ADDED Requirements
### Requirement: Report configured source installation during execution
Level 9 SHALL report the minimum number of names attributed to Blizzard Lua across configured loads for each client. Zero SHALL prevent HIGH confidence without disabling packaged fallback. Runtime UI errors SHALL retain their origin and omit argument values across tests.

#### Scenario: One source path fails
- **WHEN** one client loads a configured source and the other installs no names
- **THEN** only the latter receives the zero-provider warning and confidence limitation

#### Scenario: Repeated helper failures
- **WHEN** a source helper throws during two addon tests
- **THEN** the combined report counts both failures as source errors and omits private arguments

#### Scenario: Packaged only
- **WHEN** no source is configured
- **THEN** the existing packaged-only confidence rules and output format remain unchanged
