## Why
Era scrolling history calls a font refresh that returned nothing and kept no color state. Both client snapshots use named tags.

## What Changes
Resolve named markup from each client's captured palette and expose a copied snapshot to addon tests.

## Impact
Level 9 gains a ctx 8 helper on both clients. Item quality overrides remain specific to Forever.
