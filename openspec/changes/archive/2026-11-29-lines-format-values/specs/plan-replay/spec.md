## MODIFIED Requirements

### Requirement: Lines built from format strings are found
`ct.py lines` SHALL count an asserted line as found when it is part of the text a format string in the addon source can produce, with each placeholder (`%s`, `%d` and the other `string.format` conversions) read as any text and `%%` as a percent sign. At least 8 characters of the asserted line, and at least half of them, SHALL be proven by the source, so a string made mostly of placeholders, or one placeholder that takes the rest of the line, does not match everything. A character is proven when it comes from the format string's own literal text, or when it is part of a placeholder's whole text and that text equals a quoted string of 3 characters or more, with no format conversion, in the same file as the format string.

#### Scenario: Asserted text spans placeholders
- **WHEN** the source has `("trigger %s%s%s (bags=%s free)"):format(...)` and the plan asserts `trigger go sell (bags=`
- **THEN** `ct lines` reports the line as found

#### Scenario: One placeholder takes the rest
- **WHEN** the source has `("trigger %s (boxes=%s"):format(...)` and the plan asserts `trigger go sell (bags=`
- **THEN** `ct lines` reports it as not found, because only 8 of its 22 characters come from the format string

#### Scenario: Placeholders alone
- **WHEN** the source has `("%s %s"):format(a, b)` and the plan asserts a line no other source text contains
- **THEN** `ct lines` still reports it as not found

#### Scenario: A short prefix with a quoted value
- **WHEN** a file has `Log("popup: %s", kind)` and `answer("cancel")`, and the plan asserts `popup: cancel`
- **THEN** `ct lines` reports the line as found, because 13 of its 13 characters are proven

#### Scenario: A value quoted elsewhere
- **WHEN** a file has `Log("popup: %s", kind)`, `"allow"` is quoted only in another file, and the plan asserts `popup: allow`
- **THEN** `ct lines` reports it as not found
