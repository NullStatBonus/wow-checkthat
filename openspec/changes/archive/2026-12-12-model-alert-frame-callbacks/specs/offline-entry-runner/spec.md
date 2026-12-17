## ADDED Requirements

### Requirement: Level 9 built-in alert setup
The offline runner SHALL route captured built-in alert queues to setup handlers that populate pooled frames from supplied state and apply client-specific overrides.

#### Scenario: Mount toast quality
- **WHEN** a mount record becomes a visible collection alert
- **THEN** Era uses epic quality and Forever uses common quality

#### Scenario: Unknown achievement
- **WHEN** an achievement alert is displayed without its required record
- **THEN** the runner rejects display and reports the unresolved setup without recording the payload

#### Scenario: Cosmetic frame reuse
- **WHEN** a Forever cosmetic alert is released and a different appearance uses the same frame before the first item loads
- **THEN** the old effect timers are cancelled and the original item callback cannot overwrite the second appearance

#### Scenario: Quest reward update
- **WHEN** a late reward matches a visible quest or invasion alert
- **THEN** the matching frame receives the reward and unrelated alerts retain their current state
