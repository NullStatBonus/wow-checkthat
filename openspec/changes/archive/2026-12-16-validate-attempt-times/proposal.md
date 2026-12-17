## Why

A card can earn verification credit or supply a regression fact even when it finished after the run ended (#925).

## What Changes

- Check the recorded time sequence for each card independently.

## Impact

Strict drift, addon verification and failed fact replay share the check. Saved data stays unchanged.
