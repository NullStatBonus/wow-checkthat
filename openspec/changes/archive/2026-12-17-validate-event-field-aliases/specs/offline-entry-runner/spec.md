## ADDED Requirements

### Requirement: Event field aliases
The simulator audit and level 9 addon injection checks SHALL validate UnitTokenVariant as a string and UnitCastBarID, VoiceChatID, time_t, WOWMONEY and fileID as numbers when present.

#### Scenario: Numeric token on a power event
- **WHEN** an addon receives UNIT_POWER_UPDATE with a numeric unit token
- **THEN** the simulator audit flags the first field for a simulator callback and the injection check limits confidence for a test injection

#### Scenario: Optional cast bar
- **WHEN** an otherwise valid spellcast event carries nil in an optional cast bar field
- **THEN** the field passes both type checks
