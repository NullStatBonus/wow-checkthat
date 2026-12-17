## Context
Both clients expose freeze and isfrozen. LuaJIT assignments to existing keys bypass metatable handlers.

## Goals
Preserve identity and ordinary table operations. Detect mutations visible at check time.

## Decisions
Use a per-client weak-key registry. Record the first raw snapshot and real metatable. Compare reference identity and allow unchanged NaN values. Skip weak entries to avoid retaining them.

## Risks
A restored change escapes detection. Self-references can retain snapshots until teardown.

## Non-Goals
Immediate write errors and ownership checks remain open under #869 and #547.
