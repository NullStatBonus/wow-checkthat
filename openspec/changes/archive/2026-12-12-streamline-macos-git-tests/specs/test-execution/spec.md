## ADDED Requirements

### Requirement: Keep Git selection during gate tests
Gate tests MAY resolve the macOS system Git launcher once per module. They SHALL preserve the selected Git helper directory, run every command and restore the original worker environment on module cleanup.

#### Scenario: Custom installation
- **WHEN** PATH selects a Git other than the macOS system launcher
- **THEN** gate tests keep that executable without querying xcrun

#### Scenario: Lookup failure
- **WHEN** the selected executable cannot be resolved
- **THEN** tests proceed with the original Git environment

#### Scenario: Successful lookup
- **WHEN** macOS resolves the system launcher to the selected executable
- **THEN** direct Git commands use that executable by its full path and other commands retain their original arguments
