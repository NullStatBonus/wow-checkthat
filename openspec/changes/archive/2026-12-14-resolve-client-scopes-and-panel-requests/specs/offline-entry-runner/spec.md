## ADDED Requirements

### Requirement: Stable addon scopes and client-specific service reads
Level 9 SHALL preserve the original addon environment independently of stock exports and resolve service fixtures on their supported clients.

#### Scenario: Addon replaces its global table variable
- **WHEN** an addon assigns another table to _G
- **THEN** both environment queries still return the original addon environment and ordinary stock callbacks retain their export scope

#### Scenario: Era selection changes
- **WHEN** a selected reforge item is replaced
- **THEN** its option records are no longer available and the bank bonus query remains subject to bank availability

#### Scenario: Forever panel request and fixture results
- **WHEN** a test requests a covenant landing panel with local stock source
- **THEN** the stock bootstrap forwards the load result independently of credits data and one-shot treasure picker notifications
