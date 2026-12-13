## Context

Each client supplies its own frame methods and callbacks. The packaged harness needs the same observable transitions with explicit fixtures.

## Goals / Non-Goals

Cover shared callbacks (#547). Leave native rendering, server responses and protected input to separate evidence (#644, #701, #747).

## Decisions

Replace generated methods only, except for menu operations tied to a private registry. Route those through the same description objects as the packaged menu manager. Keep empty extension points outside modeled credit. Use client-specific stance art, input visibility, health listeners and attack color.

## Risks / Trade-offs

Fixtures can exercise sorting and state changes without reproducing server ordering, actual frame geometry or animation timing under load. Local-source menu tests share registry code with packaged tests.
