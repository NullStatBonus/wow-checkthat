## ADDED Requirements

### Requirement: Inspect refreshed Forever item colors
Level 9 SHALL expose a copied map of resolved item quality RGB triples through ctx.itemTextColors for Forever font strings.

#### Scenario: Refresh one visible line
- **WHEN** a quality override changes and the stock scrolling frame refreshes a visible line with a history entry
- **THEN** the line reflects the new RGB values and an unrefreshed line retains its old values
- **AND** source markup and the base text color stay unchanged

#### Scenario: Replace tagged text
- **WHEN** a font string receives plain text
- **THEN** its previous quality colors are absent
