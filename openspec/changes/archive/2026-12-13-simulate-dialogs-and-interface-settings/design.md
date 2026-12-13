## Context

The packaged event utilities can coexist with a source-loaded registry. Capturing an earlier registry lost callbacks on Era.

## Goals / Non-Goals

Support supplied UI controls on both clients. Live font metrics, XML startup and rendering remain under #547 and #743. Console execution (#639) and server submissions (#704) remain outside the simulator.

## Decisions

Register event helpers against the active registry. Keep native font metadata fixture-driven and approximate console edit distance with byte comparisons. Limit attribute copies to primitive fields and one nested level before installing stock methods.

## Risks / Trade-offs

Fixture dimensions and native ranking can differ from the client. Mark empty virtual methods as defaults. Check packaged and source-backed configurations independently.
