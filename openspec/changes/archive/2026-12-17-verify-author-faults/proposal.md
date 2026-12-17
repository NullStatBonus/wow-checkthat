# Proposal

## Why

A broken bag counter and a constant assertion passed both clients' offline checks (#994). The shared seed suite exercises the toolkit, while the pilot's targeted faults cover only RowCheck. The extracted toolkit also lacks the mutation module (#993). A conflicting visual result can be hidden by a pending card (#995).

## What Changes

- Allow authors to select specific built-in mutations and require the designated assertion to catch them on each selected client.
- Ship and exercise the mutation command in the extracted toolkit. Provide a complete HelloCT example.
- Surface finished disagreements before more in-game actions. Keep unrelated work available.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `addon-verification` gains optional author faults, a packaged command check and conflict-aware continuation.

## Impact

Offline tools, packaging, examples and guides. The report gains additive fields. No in-game or saved data change.
