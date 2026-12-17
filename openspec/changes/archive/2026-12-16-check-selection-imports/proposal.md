## Why

A same-input conflict could escape the explicit pair importer when it was recorded in a watch diagnostic or earlier import (#911).

## What Changes

- Validate the pair against both histories before merging.
- Apply the same legacy comparison to earlier imports.

## Impact

Explicit selection import only. The original private preview stays available.
