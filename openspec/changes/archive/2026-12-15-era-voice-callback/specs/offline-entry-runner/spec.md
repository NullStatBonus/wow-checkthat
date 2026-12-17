## ADDED Requirements

### Requirement: Direct Era voice callback with explicit strings
Level 9 with pinned Era UI SHALL use the stock voice callback when a fixture supplies nonempty leave and syntax strings. It SHALL preserve the missing alias and avoid creating global strings.

#### Scenario: Help and leave
- **WHEN** the addon calls the callback with an empty message and then the supplied leave word in a different case
- **THEN** it displays the supplied syntax and deactivates the active channel through the stock handler

#### Scenario: No strings
- **WHEN** the fixture is absent or reset
- **THEN** calls retain the unresolved response

#### Scenario: Invalid replacement
- **WHEN** a replacement omits either required string
- **THEN** it fails before changing the active snapshot
