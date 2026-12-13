## ADDED Requirements

### Requirement: Apply quest rewards together
The simulator SHALL verify space for fixed and chosen rewards before crediting items, XP and money or completing the quest. Explicit item stack limits and recorded limits SHALL guide placement. Missing stack limits SHALL remain supported.

#### Scenario: A partial stack fits but another item does not
- **WHEN** the complete payout cannot fit in ordinary bags
- **THEN** the simulator signals an inventory error and leaves the active quest, money, XP and inventory unchanged

#### Scenario: Multiple delayed requests target the same quest
- **WHEN** two requests for one active quest settle
- **THEN** the character receives the payout once and callbacks see the committed state

### Requirement: Preserve transaction state before addon startup
Same-character reloads SHALL restore quest state, XP, level, money and bags before the addon runs.

#### Scenario: Reload a completed quest
- **WHEN** an addon queries the character at login after a payout
- **THEN** it observes the updated balances and cannot collect the same completed quest again
