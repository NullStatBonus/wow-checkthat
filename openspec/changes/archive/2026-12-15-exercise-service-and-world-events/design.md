## Context
The two pinned catalogs differ in service availability, request APIs and payload contracts.

## Goals
Reach success and failure paths from existing fixtures without introducing service implementations.

## Decisions
Check guild bank availability and outfit capacity. Drive commodity purchases, crafting orders, currency transfers, upgrades and outfit saves on Forever. Exercise socket confirmation, travel, support and community events on both builds. Use the existing tooltip comparison helper. Compare the combined trace with prior event and trigger pairs.

## Risks
The support status callback has no generated payload definition. The report preserves that uncertainty. Simulated replies cannot establish server access.

## Non-Goals
Additional catalog gaps remain in #877. Build calibration remains in #494.
