## ADDED Requirements

### Requirement: Preserve the source of table and protected test callbacks

Level 9 SHALL attribute a tail-returned client query to the addon when a test calls its function through an indexed table, a field alias, pcall or xpcall. The optional runtime gap trace SHALL use the recovered addon source for these calls and for captured addon callbacks.

#### Scenario: Addon callback returns an unsupported answer

- **WHEN** a test calls an addon callback from a table or through a protected call and the callback directly returns an unsupported API result
- **THEN** the answer limits confidence, and tracing identifies the addon without exposing its arguments

#### Scenario: Test setup uses the same field name

- **WHEN** a test table holds a client query at a key also present on the addon namespace
- **THEN** the test call does not lower addon confidence or count as an addon hit
