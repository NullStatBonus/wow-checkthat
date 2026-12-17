## ADDED Requirements

### Requirement: Distinguish ordinary quest choice results by client

The level 9 simulator and evidence comparison SHALL apply the observed five-result shape to ordinary Classic Era quest choices. The comparison SHALL preserve missing signatures and withhold native verification for shape alone.

#### Scenario: Ordinary choice on Era
- **WHEN** a quest offers a populated item choice
- **THEN** the Era getter returns name, texture, count, quality and usability in that order and no item ID

#### Scenario: A different source of item information
- **WHEN** the same item is read from the quest log, as a required or fixed reward, or on Forever
- **THEN** the Era choice observation does not change that result
