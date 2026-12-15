## ADDED Requirements

### Requirement: Offline token and quest confirmation state
Level 9 SHALL use available stock token dialogs with private state and maintain pending shared quest offers.

#### Scenario: Quote expiry
- **WHEN** a token sale confirmation exceeds its supplied lock duration
- **THEN** the stock dialog closes and the pending request clears without spending money or delivering a token

#### Scenario: Pending quest withdrawal
- **WHEN** a quest snapshot replaces an unaccepted share with no offer
- **THEN** a later confirmation cannot add the withdrawn quest

#### Scenario: Indexed active quest
- **WHEN** an active quest giver entry omits level and completion
- **THEN** the matching logged quest supplies them
