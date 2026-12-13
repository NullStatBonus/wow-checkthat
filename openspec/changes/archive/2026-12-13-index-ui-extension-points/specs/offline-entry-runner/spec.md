## ADDED Requirements

### Requirement: Explicit mixin extension declarations

The source-backed level 9 runner SHALL recognize reviewed override instructions only for empty methods whose installed definition matches the indexed source and line.

#### Scenario: Inherited declaration

- **WHEN** a derived mixin inherits an explicitly documented empty extension method
- **THEN** direct calls remain defaults and the inventory recognizes the extension point even after a cached reload

#### Scenario: Replacement or return value

- **WHEN** another source replaces an extension method with an unmarked placeholder or the marked method returns a value
- **THEN** the original annotation does not classify the installed method as an empty extension point
