## ADDED Requirements

### Requirement: Staged trainer opening
Level 9 SHALL treat zero-argument OpenTrainer as a chosen transition for an explicitly closed trainer on either client.

#### Scenario: Trainer callback reenters
- **WHEN** the addon opens a staged trainer and calls OpenTrainer again inside TRAINER_SHOW
- **THEN** the handler sees the open trainer and its services exactly once without a purchase

#### Scenario: No trainer supplied
- **WHEN** the addon calls OpenTrainer after CloseTrainer cleared the fixture
- **THEN** the call remains unsupported and no trainer appears
