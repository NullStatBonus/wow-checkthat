## Why
Level 9 allowed addon code to freeze UIParent and shared widget methods despite both clients restricting callers to their own tables (#968).

## What Changes
Track preexisting frames and the shared tables for each widget type by identity.

## Impact
Invalid freeze calls now fail before changing shared state. Addon copies remain independent.
