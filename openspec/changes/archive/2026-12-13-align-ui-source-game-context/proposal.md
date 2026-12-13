## Why
An in-game API stub returned a truthy object during source initialization. It selected login-screen code and prevented model camera setup.

## What Changes
Use the in-game boolean default while loading, wait for character providers before model initialization, preserve settings callbacks and classify the in-game dialog hook correctly.

## Impact
Source-enabled level 9 on both clients. No addon changes.
