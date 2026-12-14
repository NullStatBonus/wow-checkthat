## ADDED Requirements
### Requirement: Observe gameplay progress
The listener SHALL observe quest progress, map layers, pet actions, device connections and spellbook changes through fixture transitions.

#### Scenario: Complete a quest
- **WHEN** a quest with automatic completion reaches its goal
- **THEN** the listener receives the quest ID once even if the next snapshot reorders the log

#### Scenario: Refresh an override
- **WHEN** a replacement spell changes icon
- **THEN** the callback names its base spell
