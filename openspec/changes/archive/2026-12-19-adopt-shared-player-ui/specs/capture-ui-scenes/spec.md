## ADDED Requirements

### Requirement: Respect multiline layout under font calibration
A wrapped label SHALL retain the available line count at calibrated fractional line heights without masking actual clipping.

#### Scenario: A label uses two lines
- **WHEN** a two-line label is viewed at full or reduced scale with a calibrated font estimate
- **THEN** the viewer preserves wrapping and distinguishes a fractional line adjustment from clipped glyphs

#### Scenario: Content exceeds the available area
- **WHEN** the text needs more space than its one-line or two-line bounds allow
- **THEN** the browser check still reports genuine overflow
