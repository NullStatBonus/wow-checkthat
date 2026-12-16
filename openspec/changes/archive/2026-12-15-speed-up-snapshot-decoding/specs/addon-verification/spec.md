## ADDED Requirements

### Requirement: Decode plain client snapshot strings directly
The shared JSON reader SHALL decode unescaped keys and string values without joining fragments and preserve existing escape handling.

#### Scenario: Plain and escaped strings share a snapshot
- **WHEN** the reader encounters empty, plain and escaped strings in one snapshot
- **THEN** it returns the original values and joins fragments only for strings that contain escapes
