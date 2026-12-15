## ADDED Requirements

### Requirement: Catalog event reference evidence
The pinned source scan SHALL report unobserved catalog events separately from addon listener gaps and distinguish loaded Lua, other Lua and XML references.

#### Scenario: Unused template
- **WHEN** an XML template references an unobserved catalog event
- **THEN** the report includes the XML reference without granting event delivery credit
