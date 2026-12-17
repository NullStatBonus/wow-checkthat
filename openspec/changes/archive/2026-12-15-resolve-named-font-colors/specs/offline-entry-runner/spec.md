## ADDED Requirements

### Requirement: Inspect named font colors on both clients
Level 9 SHALL return copied named RGB triples through ctx.namedTextColors using the selected client's captured palette.

#### Scenario: Refresh named markup
- **WHEN** a font string receives new text or OnColorsUpdated
- **THEN** its snapshot reflects recognized named tags in the current text and preserves the base text color
- **AND** escaped, unknown and item quality tags produce no named entry
