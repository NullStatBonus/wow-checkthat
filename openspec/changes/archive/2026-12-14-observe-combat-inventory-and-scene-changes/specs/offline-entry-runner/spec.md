## ADDED Requirements

### Requirement: Offline inventory requests and panel transitions
Level 9 SHALL expose simulated world drops, explicit combat hits and available stock panel logic.

#### Scenario: Drop a split stack
- **WHEN** an offline left click on WorldFrame requests deletion of a split stack
- **THEN** confirmation can remove only the held portion and cancellation preserves the item

#### Scenario: Change scene
- **WHEN** a Forever fixture replaces a default scene with a minigame
- **THEN** the old scene closes before the new open notification and the stock manager activates its mode

#### Scenario: Observe achievements
- **WHEN** an achievement is earned under an available child category with the Forever tracker loaded
- **THEN** the parent reports the unviewed challenge until the child category is viewed
