## Context
The tutorial bootstrap loads separately from its handler. Static references can reveal argument shapes without proving execution.

## Goals
Expose such references in bulk and exercise the documented event scope.

## Decisions
Prefilter candidates, reuse the Lua lexer and parse XML handler bodies. Keep the event payload separate from ordinary combat data. Restore enclosing callbacks after nested delivery.

## Risks
Static calls may belong to disabled modes. The three query positions are chosen from a handler, with no native tuple length claim.

## Non-Goals
Full native payload calibration and other unsupported gaps remain under #494 and #547.
