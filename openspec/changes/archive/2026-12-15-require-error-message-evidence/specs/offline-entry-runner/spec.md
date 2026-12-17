## ADDED Requirements

### Requirement: Error message evidence for required checks
The runner SHALL withhold scenario credit when expected error text matches only a standard Lua source location or traceback. It SHALL preserve the original assertion return value.

#### Scenario: The filename contains the expected text
- **WHEN** a test in test_marker.lua expects marker and raises an unrelated error
- **THEN** the required label stays missing even though the legacy assertion succeeds

#### Scenario: A nested entry raises the expected error
- **WHEN** an entry fails and the expected text occurs in its actual error message
- **THEN** the required check receives credit
