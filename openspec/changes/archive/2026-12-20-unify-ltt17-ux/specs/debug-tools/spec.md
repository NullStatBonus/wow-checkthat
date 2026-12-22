## MODIFIED Requirements

### Requirement: Copyable report
The native LTT copy window SHALL show the version, client, build, settings, current run status, failures and recorded lines for /ct log. The local report SHALL remain read-only.

#### Scenario: Copy
- **WHEN** the report opens
- **THEN** its text is selected-all ready for Ctrl+C

#### Scenario: Same window as the sibling addons
- **WHEN** the report opens
- **THEN** it shows a title bar, the status line "Press Ctrl+A to select everything, then Ctrl+C to copy." and a text box that ignores typing

#### Scenario: Copy controller unavailable
- **WHEN** the copy controller cannot open
- **THEN** the addon explains how to retry without exposing the report in chat
