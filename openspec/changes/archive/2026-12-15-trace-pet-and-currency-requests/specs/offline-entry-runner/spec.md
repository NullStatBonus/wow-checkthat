## ADDED Requirements

### Requirement: Pet book and trade currency request traces
Level 9 SHALL retain ordered requests only for opted-in fixtures, report matched calls as chosen and clear the traces on reset and reload.

#### Scenario: Pet spellbook request
- **WHEN** a pet with traceSpellbookActions enabled receives SetSpellbookPetAction with a positive integer slot and a positive integer or nonempty string target
- **THEN** petSpellbookRequests retains both arguments without changing the pet bar or cursor on either client

#### Scenario: Currency offer
- **WHEN** SetTradeCurrency receives a positive integer type and a nonnegative integer amount in an open Forever trade with traceCurrency enabled
- **THEN** tradeCurrencyRequests records both values without changing balances or acceptance or firing trade events

#### Scenario: Unsupported request
- **WHEN** a fixture is absent, the argument shape is invalid or the trade is still pending
- **THEN** the call retains empty-call reporting and creates no record
