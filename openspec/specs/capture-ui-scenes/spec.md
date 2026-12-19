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
