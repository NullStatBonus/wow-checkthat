## ADDED Requirements

### Requirement: Report resolved dimensions before rendering
At level 9 the size queries SHALL reflect bounds from all-points anchors, including nested children, with or without a capture.

#### Scenario: Parent dimensions change
- **WHEN** a sized parent is resized before an anchored child lays out its contents
- **THEN** width, height and combined size reflect the resolved rectangle through every anchored level

#### Scenario: Remove anchors
- **WHEN** a frame clears the anchors that supplied its extents
- **THEN** subsequent size reads do not use the old inherited bounds

#### Scenario: Resize an initialized linear list
- **WHEN** a level 9 addon initializes a stock scroll box with a linear view and changes its size
- **THEN** the view reports a linear layout and the box delivers one callback with the new dimensions
- **AND** the pinned Blizzard UI handles the resize without a source error on either client
