## Context
Stock HybridScrollFrame caches its lookup scope. Stock files and addons have different environments.

## Goals
Preserve table identity and keep fixture reads separate from live feature availability.

## Decisions
Capture the addon table before files run. Keep source proxies local. Read reforge options by current ID and isolate returned rows. Use existing guild bank eligibility. Load only stock bootstrap files for the three landing panels.

## Risks
The selected item, credits and quest notification are explicit fixtures. Live timing remains unknown.

## Non-Goals
Panel activation, reforge transactions and undocumented service outcomes remain outside this change (#547, #753).
