## Why

Coverage rejected the Forever probe plan because the slash handler compares msg with literal commands (#914).

## What Changes

Include literal command branches from inline SlashCmdList registrations in the source inventory.

## Impact

Coverage reports can include additional unused commands. Plan execution stays unchanged.
