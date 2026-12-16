## ADDED Requirements

### Requirement: Direct selection reads remain available for calibration
The U6 reader SHALL distinguish an explicit watch startup from an offline direct call.

#### Scenario: Direct read after startup
- **WHEN** a calibration calls the reader without an event on an unsaved eligible target
- **THEN** the reader returns the scene and observed fields without storing a target change
