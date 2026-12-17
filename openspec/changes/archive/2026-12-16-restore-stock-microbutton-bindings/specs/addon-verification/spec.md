## ADDED Requirements

### Requirement: Preserve stock panel dependencies at level 9

The harness SHALL reuse stock panel bindings and child identities when the matching UI source is active.

#### Scenario: Open Forever Macros

- **WHEN** the stock macro editor opens
- **THEN** microbuttons use their stock updates and modes, group finder resolves named tabs and Legacy starts locked unless configured otherwise

#### Scenario: Initialize Communities by global name

- **WHEN** the named Communities list initializes its view
- **THEN** its scroll target and shadow textures belong to the same list reached through the parent key
