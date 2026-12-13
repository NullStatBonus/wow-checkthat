# ui-source-calibration Specification

## Purpose
Verify optional UI source paths with representative client dependencies.

## Requirements

### Requirement: Keep family helpers in the utility environment
The loader SHALL run shared utility Lua and its client-family extensions together in TOC order.

#### Scenario: Family extension
- **WHEN** a shared function calls a method supplied by a subsequent family file
- **THEN** the function sees the correct client implementation at runtime

### Requirement: Exercise dependencies under each model
Tests SHALL distinguish source-backed behavior, measured fixtures and hand ports and check the selected behavior.

#### Scenario: Color wrapping
- **WHEN** the UI source delegates text wrapping to the client
- **THEN** the fake client supplies the correctly colored text

#### Scenario: Uniform list
- **WHEN** a view contains three 24-unit rows with zero spacing and three units of total vertical padding
- **THEN** its derived extent is 75 units

#### Scenario: Reused source
- **WHEN** two runs load the same client source within a process
- **THEN** they may reuse indexed files and SHALL have independent Lua state

### Requirement: Calibrate cursor anchors and expose partial tables

Level 9 SHALL scale cursor coordinates by the selected parent and subtract the horizontal inset when replacing region anchors. Coverage SHALL exclude tables with remaining stub methods from answered totals.

#### Scenario: A region follows the cursor
- **WHEN** the cursor is at 200, 100 pixels with scale 2 and a left inset of 10
- **THEN** the new anchor is at 90, 50 relative to the parent bottom left

#### Scenario: Some table methods remain stubs
- **WHEN** a table has both modeled and stub methods
- **THEN** the report classifies the table as partial
