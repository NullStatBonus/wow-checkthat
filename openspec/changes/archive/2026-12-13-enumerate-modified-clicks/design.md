## Context

Bindings_Vanilla and Bindings_Camelot differ. The Standard bindings include unrelated actions. The harness previously stored defaults without order.

## Goals / Non-Goals

Share XML defaults and ordinary binding overrides. Native enumeration order and gamepad behavior remain unverified under #547.

## Decisions

Index declarations once per source tree. Keep overrides in each character's existing bindings table. Test packaged defaults against the source. Read both Meta sides from input.keys.

## Risks / Trade-offs

XML order is a simulation choice. Missing XML falls back to packaged data. Source tests verify the matching file was actually read.
