## Why

Forever could dispatch events to 116 unimplemented handlers. A missing nested UI call could disappear from the report. The idle resurrection default could cause a false prompt.

## What Changes

- Model the remaining Forever event effects, including confirmations, player state, group membership, load-on-demand dispatch and item callbacks.
- Report unsupported calls made in those callbacks without recording event payloads.
- Add active panel geometry, close behavior, action bar visibility and optional resurrection offers on both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` extends fixture state and event handling at level 9.

## Impact

Only offline behavior, tests, bundled simulator modules and evidence guidance change. Existing plan and saved data shapes remain valid.
