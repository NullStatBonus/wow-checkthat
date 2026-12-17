## Why
The same spell could have an icon or a power cost by ID but lose those fields when queried by name or link (#949).

## What Changes
Share the player book and harvested spell lookup across level 9 spell queries. Preserve an explicitly empty power cost.

## Impact
Both client tracks. No capture format or player addon change.
