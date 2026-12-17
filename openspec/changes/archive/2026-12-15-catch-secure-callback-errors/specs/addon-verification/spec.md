## ADDED Requirements

### Requirement: Detect consumed secure callback errors
Forced addon verification SHALL fail a test if a secure callback raises an error during any load, even when a custom error handler returns normally.

#### Scenario: A background task fails before reload
- **WHEN** a timer invokes a failing secure callback, a custom handler consumes its error and the test reloads
- **THEN** verification reports the failure even if the test opts out of ordinary strict error checks
