## MODIFIED Requirements

### Requirement: Lines built from format strings are found
`ct.py lines` SHALL count an asserted line as found when a format string in the addon source can produce it (a conversion is any text) and the source proves enough of it: at least 8 characters, and half the line, of the format string's literal text; or a line of 8+ characters with 3+ literal characters where every other character is the whole text of a `%s` or `%q` that equals a quoted string (3+ characters) in the same file.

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
- **THEN** `ct lines` reports the line as found, because all 13 of its characters are proven

#### Scenario: A value quoted elsewhere
- **WHEN** a file has `Log("popup: %s", kind)`, `"allow"` is quoted only in another file, and the plan asserts `popup: allow`
- **THEN** `ct lines` reports it as not found

#### Scenario: A value next to free placeholder text
- **WHEN** a file has `("%s %s"):format(a, b)` and `"flagged"`, and the plan asserts `popup: flagged`
- **THEN** `ct lines` reports it as not found, because `popup:` is not proven

#### Scenario: A value for a number
- **WHEN** a file has `Log("count: %d", n)` and `"cancel"`, and the plan asserts `count: cancel`
- **THEN** `ct lines` reports it as not found


## ADDED Requirements

### Requirement: Comments are not source
`ct.py lines` SHALL NOT count text after `--` outside a quoted string as source, on a line of its own or after code.

#### Scenario: A value in a trailing comment
- **WHEN** a file has `Log("popup: %s", kind) -- kind is "cancel"` and no other `"cancel"`, and the plan asserts `popup: cancel`
- **THEN** `ct lines` reports it as not found
