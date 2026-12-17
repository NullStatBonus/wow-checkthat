## Why

The last Forever refresh returned no values for 17 inputs whose saved templates have longer answers. The simulator returned one nil for three APIs (#931).

## What Changes

Correct empty slot result counts and exercise the current empty states independently of the retained populated samples.

## Impact

Level 9 bag and equipment reads, spellbook regression coverage and measured contracts. The importer and saved format stay unchanged.
