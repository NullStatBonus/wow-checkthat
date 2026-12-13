## Purpose
Measure which controlled addon defects the offline runner detects.
## ADDED Requirements
### Requirement: Attribute each defect to the expected check
The runner SHALL require passing controls and a specific assertion failure for each defect on each client.
#### Scenario: Wrong diagnostic
- **WHEN** the mutant crashes or another check fails
- **THEN** the report fails and does not count detection
#### Scenario: Repeatability
- **WHEN** worker count changes
- **THEN** case verdicts remain identical
### Requirement: Keep executions explicit
The runner SHALL isolate seeded edits and report gaps and skipped comparisons.
#### Scenario: No local inputs
- **WHEN** no optional source or trusted addon is specified
- **THEN** the corpus runs offline using repository fixtures and reports skipped source comparisons

#### Scenario: Interaction totals
- **WHEN** a test uses the pointer, keyboard, wheel or drag helpers
- **THEN** each requested input contributes once, including across reload, and an automatic leave during hover adds no extra input
