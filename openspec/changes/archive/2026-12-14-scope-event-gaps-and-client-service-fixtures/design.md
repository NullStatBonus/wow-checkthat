## Context
Used event names can belong to disabled client features or restricted streams.

## Goals
Preserve all raw delivery counts. Record the gate for each deferred name.

## Decisions
Review exact event names. Use build-specific boolean returns. Keep timeline availability distinct from the player preference. Check empty global bytecode and path before attribution.

## Risks
Settings can change and historical callers cannot verify current server responses. Request traces remain local.

## Non-Goals
Remaining model, event and source gaps stay under #547, #545 and #753. No browser, real invitations or server calls.
