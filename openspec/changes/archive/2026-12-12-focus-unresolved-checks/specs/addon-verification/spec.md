## ADDED Requirements
### Requirement: Prepare focused live checks
The verifier SHALL preserve the original compiled bytes and recommend only unresolved categories and their capture prerequisites for each client.
#### Scenario: Separate categories
- **WHEN** a remaining step reads a capture from a previously verified category
- **THEN** the focused replay includes both categories in plan order and omits unrelated categories
#### Scenario: No remaining steps
- **WHEN** all current steps match on one client
- **THEN** no start command is offered for that client
