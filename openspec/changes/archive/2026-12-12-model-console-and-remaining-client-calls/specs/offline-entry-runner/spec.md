## ADDED Requirements

### Requirement: Offline runtime and display boundaries

Level 9 SHALL resolve supported console, display, localization and UI operations from current simulator state and SHALL keep unsupported script execution visible.

#### Scenario: Set a console variable

- **WHEN** a console command changes a known variable
- **THEN** an addon reading that variable sees the new value

#### Scenario: Missing display data

- **WHEN** a request for a coin icon lacks a matching tier
- **THEN** the report records a defaulted call

#### Scenario: Script text

- **WHEN** an addon calls RunScript with text
- **THEN** the simulator reports the unsupported call without executing the text
