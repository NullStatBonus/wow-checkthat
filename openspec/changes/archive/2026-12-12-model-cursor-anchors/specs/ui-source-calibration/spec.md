## ADDED Requirements

### Requirement: Calibrate cursor anchors and expose partial tables

Level 9 SHALL scale cursor coordinates by the selected parent and subtract the horizontal inset when replacing region anchors. Coverage SHALL exclude tables with remaining stub methods from answered totals.

#### Scenario: A region follows the cursor
- **WHEN** the cursor is at 200, 100 pixels with scale 2 and a left inset of 10
- **THEN** the new anchor is at 90, 50 relative to the parent bottom left

#### Scenario: Some table methods remain stubs
- **WHEN** a table has both modeled and stub methods
- **THEN** the report classifies the table as partial
