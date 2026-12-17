## ADDED Requirements

### Requirement: Widget color calibration
Level 9 SHALL compare the archived W23 color transitions on both clients using the original setter sequence.

#### Scenario: Shared vertex and text colors
- **WHEN** W23 sets font string vertex channels to (0.1, 0.2, 0.3, 0.4)
- **THEN** the subsequent text color read returns the normalized bytes (26, 51, 77, 102)

#### Scenario: Untextured status bar
- **WHEN** an addon reads the texture and sets the color on a fresh status bar
- **THEN** the texture remains absent and the color remains white
