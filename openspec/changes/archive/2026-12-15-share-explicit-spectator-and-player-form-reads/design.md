## Context
Only Forever supplies spectator caller shapes. Era Classic MountCollection uses a no-argument fallback.

## Goals
Exercise client-specific names without activating modes or supplying server outcomes.

## Decisions
Reuse the explicit spectator flag and copied target. Preserve Era empty and Forever default reporting on misses. Delegate the Era form query to the player aura provider. Remove stale intent from reload snapshots.

## Risks
Caller evidence does not establish Era signatures. Successful calls report chosen behavior.

## Non-Goals
Mode availability and live results remain unresolved under #547 and #545.
