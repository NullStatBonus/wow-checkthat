## ADDED Requirements

### Requirement: Exercise engine callbacks
The probe SHALL distinguish action glows and screen overlay callbacks.

#### Scenario: Active effect cleared
- **WHEN** the screen effect and its glow clear
- **THEN** the listener reports both hide events
