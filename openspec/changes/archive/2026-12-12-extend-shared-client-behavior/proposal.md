## Why

The packaged simulator omitted common scroll, compact frame and utility behavior. Forever rejected events that Blizzard registers through a routing table.

## What Changes

- Model scroll lists, compact frames, camera selection, cooldown pause, key chords and formatted links on both clients.
- Include the active Forever event tables in the manifest extractor and support explicit dispatch in the fixture.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` extends level 9 UI state and recognizes additional Forever events.

## Impact

Affects offline tests, the event inventory, client fixtures and author guidance. Existing plan and addon formats remain unchanged.
