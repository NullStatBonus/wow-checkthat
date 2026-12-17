## Why

Model tests alone do not establish that a faulty addon will fail verification. Query corrections in #931–#933 expose stale gear, invalid profession indices, preview point confusion and cross-unit updates.

## What Changes

Add paired working and broken addon cases for these four behaviors on Classic Era and Forever. Require simulator event traces for every clean case.

## Impact

Seeded addon fixture, corpus scanner, verification controls and maintenance guide. No changes to the in-game addon.
