# Why
Fallback audio code overwrote stock callbacks and helpers. Menu and list tests skipped initialization or selected a modeled provider when testing defaults.
## What Changes
Preserve stock audio behavior and verify actual and fallback providers separately.
