## Why
The Forever player spellbook lookup accepted only exact IDs and ignored search options. It could select an inactive slot and miss a flyout member (#962).

## What Changes
Resolve spell identifiers through the existing fixture lookup, honor search flags and preserve active slot priority. Report matching item types.

## Impact
Level 9 Forever player spellbook fixtures and queries. No change to Era availability.
