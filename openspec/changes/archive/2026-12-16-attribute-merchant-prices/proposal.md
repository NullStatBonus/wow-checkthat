## Why

A trading addon can earn HIGH confidence when its profit depends on an invented resale price (#920).

## What Changes

Read recorded unit prices from item tuples. Report assumed resale prices when addon calls depend on them.

## Impact

Level 9 merchant scenarios retain fallback behavior. Tests can provide explicit prices to avoid assumptions.
