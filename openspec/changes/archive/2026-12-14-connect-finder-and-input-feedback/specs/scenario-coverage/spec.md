## ADDED Requirements
### Requirement: Observe group formation and active input
The listener SHALL exercise premade group and input changes on both clients and dungeon queue callbacks when enabled.

#### Scenario: Resolve a dungeon proposal
- **WHEN** a pending Forever proposal is replaced with an explicit success or failure
- **THEN** the corresponding server result is delivered once and local acceptance alone cannot trigger it

#### Scenario: Change gamepad activity
- **WHEN** the current input crosses between gamepad and mouse or keyboard
- **THEN** the active flag changes once per crossing
