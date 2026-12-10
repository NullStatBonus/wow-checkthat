# Spec Delta

## ADDED Requirements

### Requirement: Forever fake client models secret values and C_Secrets
On `forever-camelot` at offline level 9, `C_Secrets.HasSecretRestrictions()` SHALL return `true`, and `UnitHealth`/`UnitPower` SHALL return secret-value proxies that satisfy `issecretvalue(v) == true` and raise on tainted comparisons or arithmetic.

#### Scenario: Forever UnitHealth returns a secret proxy
- **WHEN** addon code calls `UnitHealth("player")` on `forever-camelot` at level 9
- **THEN** `issecretvalue` returns `true` and comparing it to a number raises an error

### Requirement: Adapter and Evidence guard all return positions and check IsVisible
`Adapter.lua` SHALL check every return position (`2..n`) with `secret()`. `Evidence.lua` SHALL guard `global-value` and `frame-shown` with `secret()`, and `frame-shown` SHALL check `IsVisible()` (falling back to `IsShown()` only when `IsVisible` is absent).

#### Scenario: Hidden parent hides child in frame-shown
- **WHEN** a child frame has `IsShown() == true` but its parent is hidden so `IsVisible() == false`
- **THEN** the `frame-shown` probe evaluates to `false`

### Requirement: ctx.slash aligns with SlashCmdList metatable proxy
`ctx.slash` in `tools/entry_runner.lua` SHALL look up slash handlers through `SlashCmdList` including metatable `__index` entries, matching `Adapter.SlashOwner`.

#### Scenario: Slash handler behind metatable proxy
- **WHEN** a slash command is resolved via `SlashCmdList`'s metatable `__index`
- **THEN** `ctx.slash` invokes the handler cleanly

### Requirement: Harness restores post-stubClient snapshots and scopes jit.flush
`tests/harness.lua` SHALL support restoring a pre-initialized post-`stubClient` snapshot per `(client, level)` while preserving real `_G` iteration and `issecurevariable`, and `H.budgeted` SHALL scope `jit.flush()` to avoid flushing unrelated compiled traces unnecessarily.

#### Scenario: Snapshot restore preserves isolation
- **WHEN** two tests run back-to-back using snapshot restore
- **THEN** global mutations from the first test are absent in the second test

### Requirement: ct test supports --watch mode
`ct test --watch` SHALL monitor the addon and test files for changes and re-run the test suite automatically on save.

#### Scenario: Watch flag accepted by ct test
- **WHEN** `ct test --watch` is invoked with `--once` (or interrupted)
- **THEN** it runs the test suite and reports pass/fail status
