## Why

Known event field aliases escape type checks in both reports (#954).

## What Changes

Check six aliases in simulator callbacks and level 9 injections.

## Impact

Coverage audits and confidence reports detect more invalid fields. Callback arguments stay unchanged.
