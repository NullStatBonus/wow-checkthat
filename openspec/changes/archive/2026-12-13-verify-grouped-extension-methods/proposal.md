## Why

Some empty Blizzard callbacks share a single instruction to override them. The inventory still lists those callbacks as unresolved (#804).

## What Changes

Recognize verified group and single-method declarations. Preserve source, line and empty-body checks for the installed implementation.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` distinguishes these extension points from unreviewed empty functions.

## Impact

Source-backed level 9 gap reporting on both clients. Modeled coverage and callback behavior stay unchanged.
