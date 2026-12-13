## ADDED Requirements

### Requirement: Preserve canonical evidence while reading large files
The evidence reader SHALL retain canonical JSON, one replacement per invalid byte and existing rejection of malformed literals when scanning long strings.

#### Scenario: Truncated character
- **WHEN** a saved string ends with two bytes of a three-byte UTF-8 character
- **THEN** its encoded value ends with two escaped replacement characters

#### Scenario: Invalid escape
- **WHEN** a long quoted literal contains an invalid escape
- **THEN** the reader rejects the file and reports the byte offset
