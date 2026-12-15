## ADDED Requirements

### Requirement: Preserve partial layout application
Level 9 SHALL expose client-specific nine-slice layout data and preserve errors and partial results observed in W10.

#### Scenario: Apply Dialog
- **WHEN** an addon applies Dialog to a fresh frame
- **THEN** it receives eight textures without a center or child frame

#### Scenario: Apply unique corners without a kit
- **WHEN** an addon applies UniqueCornersLayout to a fresh frame without a texture kit
- **THEN** the call raises a formatting error after creating the top left corner
