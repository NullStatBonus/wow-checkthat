## Context
GamepadSmartNavigation imports a sibling helper. The stock sandbox already restricts import names to dotted relative paths and successful exports.

## Goals
Keep each TOC load independent. Expose only supplied data and local request arguments.

## Decisions
Keep file paths with compiled chunks, and keep export values local to each execution. Restore the caller's scope after nested load-on-demand execution. Unresolved imports retain the empty fallback. Record GM requests against explicit debug maps and kiosk starts against enabled session fixtures. Separate talent budgets from unspent points.

## Risks
Module behavior for ordinary addons is inferred from stock usage. The request records do not establish server outcomes. Legacy talent signatures come from historical sources.

## Non-Goals
Cross-addon module access, arbitrary file loading, secure context emulation and live service responses remain outside this change (#547, #753).
