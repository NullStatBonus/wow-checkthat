## Context
Existing inventory tools visit the pinned sources. The runner already resolves talent roles and handles bonus roll notifications.

## Goals
Distinguish registration from documented arity and actual delivery.

## Decisions
Reuse the source scan. Split loaded and other files and reject a mismatched manifest pin. Keep incoming loot separate from simulated actions.

## Risks
Exact literals omit dynamic events. A loaded file may contain inactive branches. Role timing is inferred.

## Non-Goals
No live timing claim, UI activation or change to scope gates (#545, #753).
