## ADDED Requirements
### Requirement: Character service attribution
The listener SHALL distinguish service actions, including travel, inspection, pet training, group formation, action range changes and encounter victory.

#### Scenario: Subscribe to range changes
- **WHEN** a subscribed slot changes range and usability
- **THEN** the listener observes range and usability callbacks from the slot change

#### Scenario: Complete an encounter
- **WHEN** an active encounter ends successfully
- **THEN** the listener observes the boss kill callback with encounter identity
