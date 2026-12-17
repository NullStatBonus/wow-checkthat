## ADDED Requirements

### Requirement: Multiline Blizzard table assignments

The level 9 source index SHALL recognize global and member assignments whose value starts on the next line.

#### Scenario: A file assigns tables across lines

- **WHEN** a top-level name or member ends a line with a single assignment operator
- **THEN** the index records its owner and excludes local declarations and comparisons

### Requirement: Forever character sidebar aliases

The source loader SHALL share Forever sidebar callbacks with the named tabs when the source tables match and all captured callbacks are still generated.

#### Scenario: Character gains a pet

- **WHEN** a pet becomes available
- **THEN** the named pet tab and the fourth sidebar row share an active tab
- **AND** the portrait callback ignores updates for other units

#### Scenario: An existing provider owns a row callback

- **WHEN** the loader finds a custom callback or a different source table
- **THEN** it preserves the row and gives no source credit for its generated methods
