## ADDED Requirements

### Requirement: Observe item lifecycle callbacks
The event probe SHALL distinguish an uncached item query from an explicit load and observe bag, merchant, personal bank, book and loot actions through the addon listener.

#### Scenario: Cold query followed by cached request
- **WHEN** a cold query completes and the fixture explicitly requests the cached item
- **THEN** the listener records GET_ITEM_INFO_RECEIVED and ITEM_DATA_LOAD_RESULT under separate triggers

#### Scenario: Confirmation and completion
- **WHEN** the fixture confirms a binding item or a pending loot roll
- **THEN** the report separates the request and confirmation callbacks
