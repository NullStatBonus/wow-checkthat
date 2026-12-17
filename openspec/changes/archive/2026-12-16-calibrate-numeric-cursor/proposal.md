## Why

The quick probe isolated the missing widget cursor transition and reproduced conflicting initial SimpleHTML heights (#899).

## What Changes

Replay the measured cursor transition and check all historical setter triples. Attribute the initial HTML height fallback to the querying addon.

## Impact

Level 9 on Era and Forever. No additional player action or recording format change.
