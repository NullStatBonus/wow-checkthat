## ADDED Requirements

### Requirement: Shared UI dependencies and confirmation state

The level 9 runner SHALL preserve supported scroll, chat, action, money and item context state across helper calls and carry Forever confirmation data through replies and timeouts.

#### Scenario: Pending spell confirmation

- **WHEN** a Forever character enters the world with active spell prompts and replies to one
- **THEN** later snapshots omit the answered prompt and retain other unexpired prompts

#### Scenario: Inventory filtering

- **WHEN** an item context selects matching equipment and bags
- **THEN** Forever exposes matching slots and tracks ownership of newly opened bags

#### Scenario: Reused confirmation frame

- **WHEN** a free gossip option follows a paid one
- **THEN** the dialog hides the previous cost and replies with the current option identifier
