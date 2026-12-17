## ADDED Requirements

### Requirement: Nonempty text on Lua-created font strings
At level 9 on both clients, a FontString created with CreateFontString SHALL require a font before accepting nonempty text. The check SHALL leave levels 1 through 8 unchanged.

#### Scenario: Missing font
- **WHEN** an addon writes nonempty text to a bare Lua font string
- **THEN** SetText raises a missing-font error and GetText still returns nil

#### Scenario: Assigned font
- **WHEN** a font string has an explicit font, assigned font object or font template
- **THEN** the addon can set and read its text
