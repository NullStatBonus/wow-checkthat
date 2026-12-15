## Why
An addon that misses an item color refresh could pass tests because font strings retained only the source markup.

## What Changes
Resolve Forever item quality tags at assignment and refresh. Expose a copy of the resulting colors to level 9 tests.

## Impact
The new optional ctx helper shares the current development contract revision. Era behavior stays unchanged.
