## Why
Level 9 startup failed without optional frame and enum data. A nested client could use an outer client's EventUtil or fail to load the harness.

## What Changes
Skip initialization that needs absent game data. Supply the harness loader privately, restore outer loader visibility and isolate nested EventUtil. Move the synthetic measurement test to a measured provider after the original provider gained an aura model.

## Impact
Level 9 harness startup, runner isolation and targeted measurement tests. Existing client recordings stay unchanged.
