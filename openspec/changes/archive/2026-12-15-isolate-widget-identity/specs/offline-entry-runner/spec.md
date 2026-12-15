## ADDED Requirements

### Requirement: Preserve level 9 widget identity
The simulator SHALL resolve level 9 widget names from creation state independently of addon fields.

#### Scenario: Anonymous row with a label
- **WHEN** an addon stores a font string in an anonymous row's name field
- **THEN** a button template can create its regions and expand $parent using the nearest named ancestor

#### Scenario: Global alias
- **WHEN** an addon sets a button's name field to a global alias
- **THEN** the original creation name still identifies the button for click lookup
