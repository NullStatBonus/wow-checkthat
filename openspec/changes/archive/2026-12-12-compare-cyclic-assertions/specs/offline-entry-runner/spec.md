## MODIFIED Requirements

### Requirement: The hook context is a public API
Each hook and `ct test` test SHALL receive a `ctx` with `ns` (the current load’s private namespace), `client` (`era` or `forever`) and `level`. Fields SHALL only be added, never removed or changed in meaning.

#### Scenario: Combat and the clock from a hook
- **WHEN** a hook calls `ctx.combat(true)`, then `ctx.advance(2)`
- **THEN** `InCombatLockdown()` is true in the addon's timer callback that comes due

#### Scenario: A reload from a test
- **WHEN** a test sets a saved variable through the addon, then calls `ctx.reload()`
- **THEN** the addon's new load reads the value, and `ctx.ns` is the new namespace

#### Scenario: An entry from a hook
- **WHEN** the addon registered `CheckThat.Entry("MyAddon", "count", fn)` and a hook calls `ctx.entry("count")`
- **THEN** it returns what `fn` returns, and `ctx.entry("nope")` returns nil

#### Scenario: Context events and time
- **WHEN** the caller drives the fake client
- **THEN** `fire(event, ...)` SHALL return the number of frames and raise on handler or level 4 validation errors. `advance(seconds)` SHALL run due timers and propagate errors. `combat(on)` SHALL change combat state, firing PLAYER_REGEN_DISABLED before lockdown and PLAYER_REGEN_ENABLED after leaving lockdown from level 7.

#### Scenario: Context mock replacement
- **WHEN** the caller uses `mock(api, rules)`
- **THEN** it SHALL replace answers from the next call through the test or group, surviving reload with the same function and group count from `mockCalls(api)`. It SHALL accept block mock shapes including `recording` and raise for invalid shapes, unavailable functions or names outside the allow list.

#### Scenario: Context assertions
- **WHEN** a caller checks a result
- **THEN** `eq(got, want, what)` SHALL check equality and `same(got, want, what)` SHALL compare deeply with cycle protection and report the first differing path. `ok(value, what)` SHALL reject false or nil. `raises(fn, text, what)` SHALL require an error containing the literal text.

#### Scenario: Context reload
- **WHEN** a test or hook calls `reload()` directly
- **THEN** it SHALL perform a reload step and update `ctx.ns` or raise the step error. Calls from a dispatched handler are unsupported.

#### Scenario: Context integration
- **WHEN** a caller uses addon integration methods
- **THEN** `entry(name, ...)` SHALL call the addon’s own entry as addon code, return its values or nil for an absent entry, and raise in combat or on error. `reports()` SHALL return this load’s fact lines from `CheckThat.Report`. `run(event, info)` SHALL be available in `ct test` and raise in an offline block.

#### Scenario: A cyclic table recurs against different expected tables
- **WHEN** a deep comparison reaches the same actual table with a distinct expected table
- **THEN** it SHALL compare each pair once by identity even if the expected tables share a custom equality method
- **AND** it SHALL report a differing field without crediting the failed check
