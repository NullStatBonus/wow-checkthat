## Why

The source index skips table assignments that end a line with an equals sign. Forever character sidebar callbacks remain stubs even after the source defines them (#802).

## What Changes

Index multiline global and member assignments. Restore the shared identity of the four named sidebar tabs and their array rows.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` uses the source definitions for character sidebar availability and pet events.

## Impact

Level 9 source indexing on both clients and sidebar loading on Forever.
