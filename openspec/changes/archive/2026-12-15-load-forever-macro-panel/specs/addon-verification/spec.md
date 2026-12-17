## ADDED Requirements

### Requirement: Use the pinned Forever editor on demand

With pinned Forever UI source the level 9 runner SHALL use the stock Macros editor when ShowMacroFrame requests it.

#### Scenario: First and subsequent editor opens

- **WHEN** ShowMacroFrame opens a previously unloaded editor
- **THEN** one ADDON_LOADED event occurs for Blizzard_MacroUI and MacroFrame is shown under UIParent
- **AND** a second call preserves the startup function and sends no second load event

#### Scenario: Editor source unavailable

- **WHEN** the runner has no pinned stock editor TOC
- **THEN** the existing load status fallback remains available without creating editor frames
