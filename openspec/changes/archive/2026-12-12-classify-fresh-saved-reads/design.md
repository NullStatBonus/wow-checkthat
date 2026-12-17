## Context
HelloCT and the seeded controls initialize their saved table on ADDON_LOADED.
## Goals / Non-Goals
Recognize the narrow verified case. Keep strict census checks and raw diagnostics. Avoid inferring addon intent from a name alone.
## Decisions
Count reads per load. Check the addon's own declarations, seed absence, load phase and resulting value. An unexplained read wins across loads, cases and files.
## Risks / Trade-offs
Other valid patterns may retain PARTIAL. A test still needs assertions for data integrity.
