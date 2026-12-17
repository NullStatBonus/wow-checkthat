## ADDED Requirements

### Requirement: Event identity follows dispatch scope

Level 9 SHALL resolve the current event ID from the caller's explicit event map and keep profile samples separate.

#### Scenario: A callback triggers another event

- **WHEN** the nested callback returns
- **THEN** the outer callback reads its original event ID

### Requirement: Client metadata remains isolated

Level 9 SHALL return independent console collection and script records without executing their contents.

#### Scenario: A consumer edits an element

- **WHEN** a consumer changes a nested collection reference in the result
- **THEN** the next lookup still has the configured reference
