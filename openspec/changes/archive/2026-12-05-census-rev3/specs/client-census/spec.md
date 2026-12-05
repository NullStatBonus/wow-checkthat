## ADDED Requirements

### Requirement: Census rev 3 records fixed client values
At the end of a complete walk the census SHALL record, as rev 3, the no-argument answers of the functions on `Census.RETURNS`, each console variable's default, each named font object's font, the item quality colours and the tables on `Census.LOWER_TABLES`, leaving out any value that holds private text. `ct census` SHALL write these keys to the manifest, and the client slice SHALL carry them.

#### Scenario: Fixed values
- **WHEN** a census completes on a client that answers `GetPhysicalScreenSize` with 2560, 1440 and has the CVar `minimapZoom` with default "0"
- **THEN** the stored census has `rev = 3`, `returns.GetPhysicalScreenSize` 2560 and 1440, and the CVar default, and the log has the returns line

#### Scenario: Private text
- **WHEN** an answer or a CVar name holds the player's name
- **THEN** it is left out
