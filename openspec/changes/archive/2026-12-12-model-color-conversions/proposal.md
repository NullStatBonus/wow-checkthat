## Why

The full inventory (#547) shows typed color defaults and hundreds of GetHSL stubs (#548). They cannot detect a wrong color transformation.

## What Changes

Implement level 9 RGB, HSV and HSL conversions, text formatting and color mixin reads. Record fixed numeric samples through CTProbe.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` – model color conversions and markup.

## Impact

Offline harness and existing CTProbe record list. The shipped addon and saved format stay unchanged.
