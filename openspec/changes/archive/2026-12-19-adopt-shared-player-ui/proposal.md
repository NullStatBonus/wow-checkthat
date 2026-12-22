# Proposal

## Why

CheckThat has separate controls for running a checklist, changing settings and copying evidence. Authors need predictable input and clear return paths while their tests continue to collect evidence. Existing compiled plans and the standalone test runner must keep working.

## What Changes

- Adopt the shared LibThatThat 1.0.16 controls in the player addon for #817. Keep the current step, verdicts, profiles, validation and secure Run action under CheckThat control.
- Keep the displayed local log separate from timestamps and text used by old evidence checks. Document API 5, optional snapshots and evidence clocks for #1015.
- Verify the settings and About layouts by resolving nested anchored sizes in level 9 and preserving multi-line font layout in the browser for #1046 and #1047. Load the complete Blizzard linear view before handling list resizes for #1048.
- Compare a working, addon-specific HTML review with the existing workflows before changing the player UI. Record native and offline results separately.

## Capabilities

### New Capabilities

### Modified Capabilities

- `addon-settings` — Share the window, page lifecycle, the shared Profiles widget and provider diagnostics.
- `test-runner-ux` — Preserve the host decision and protected click while using shared presentation.
- `debug-tools` — Route logging, chat and read-only copies through the active provider and protect old evidence.
- `offline-entry-runner` — Resolve sizes for anchored controls before a capture.
- `capture-ui-scenes` — Honor wrapping when matching calibrated line heights.

## Impact

Player addon, embedded dependencies, package checks, Lua simulation, browser viewer, author documentation and regression tests. The simulator, CLI and skill toolkit retain their independent installation. Plans, runs and exported strings keep their current formats.
