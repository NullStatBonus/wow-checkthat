## ADDED Requirements

### Requirement: Record restricted target and outage attempts
When explicitly enabled, level 9 SHALL record each zero-argument TargetToggle, OutageDetected and ClearOutage attempt in order with the current combat flag. Both clients SHALL report request-only scope.

#### Scenario: Toggle during combat
- **WHEN** addon code calls TargetToggle during combat with the trace enabled
- **THEN** the record names the API and marks combat true without changing the target or asserting permission

#### Scenario: Unsupported argument or disabled trace
- **WHEN** an addon supplies arguments or the trace is disabled
- **THEN** no attempt is appended and the fallback diagnostics remain available
