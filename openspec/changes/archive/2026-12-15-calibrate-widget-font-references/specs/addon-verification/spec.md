## ADDED Requirements

### Requirement: Fresh widget font references
Level 9 SHALL distinguish absent button references from assigned font strings and font objects on both clients.

#### Scenario: Fresh button or check button
- **WHEN** a test queries the label or the normal, highlight or disabled font before assignment
- **THEN** the getter returns a single nil and later returns the assigned reference

#### Scenario: XML button label
- **WHEN** a button has a font string under Text or text
- **THEN** GetFontString returns that label

#### Scenario: Fresh edit box or message frame
- **WHEN** a test reads the font before assigning one
- **THEN** GetFont returns nil, zero and an empty string even after a GetFontObject query
