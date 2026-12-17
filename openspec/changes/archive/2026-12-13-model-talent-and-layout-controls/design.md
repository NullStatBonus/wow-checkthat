## Context

Both talent trees depend on callback registries, shared button templates and synchronous trait events. Era loads its player panel on demand. Forever also has PvP slots and a different tooltip rule.

## Goals / Non-Goals

Exercise stage, rollback, commit, button reuse and layout changes offline. Track actual event ordering and server acceptance under #672. Remaining talent display variants and native art are tracked in #702. Layout persistence and remaining settings lifecycle gaps are in #631 and #562. Inventory remains in #547.

## Decisions

Compare previous and new state after successful edits. Dispatch changed node IDs first and currency tree IDs second. Give consumers private copies of returned records. Keep idle readings when no fixture is present. Resolve dotted callbacks at level 9 without invoking metatables. Mirror the public pool proxy, which returns a single pool. Use separate bindings for the two clients where the local UI trees differ.

## Risks / Trade-offs

Source establishes event names and payloads. Ordering and native rendering require separate evidence. A pending PvP choice can differ from the eventual server result. The Era player panel models load and visibility only.
