# capture-ui-scenes Specification

## Purpose

Provide a private browser timeline of the widget state observed in an offline test.

## Requirements

### Requirement: Capture offline UI scenes

The toolkit SHALL support this workflow only on request. At assertions, named captures and virtual intervals, record deterministic scenes, flag missing geometry and retain client identity. Keep local art private.

#### Scenario: Capture offline UI scenes

- **WHEN** a test opens and closes a window within one simulated tick
- **THEN** the timeline retains both labeled states without advancing time

#### Scenario: Ordinary runs

- **WHEN** a test runs without visual options
- **THEN** no browser, asset resolution or capture is required

### Requirement: Respect multiline layout under font calibration
A wrapped label SHALL retain the available line count at calibrated fractional line heights without masking actual clipping.

#### Scenario: A label uses two lines
- **WHEN** a two-line label is viewed at full or reduced scale with a calibrated font estimate
- **THEN** the viewer preserves wrapping and distinguishes a fractional line adjustment from clipped glyphs

#### Scenario: Content exceeds the available area
- **WHEN** the text needs more space than its one-line or two-line bounds allow
- **THEN** the browser check still reports genuine overflow
