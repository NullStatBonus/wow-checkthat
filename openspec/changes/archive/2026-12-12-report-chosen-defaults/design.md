## Context

Static provider labels alone cannot show which answer a call used. A later measurement or a test mock can replace a fallback. Some functions in the default provider implement state or return observed constants.

## Goals / Non-Goals

Record only calls that reach identified level 9 assumptions. Keep all return values and the existing strict stub rule. Live calibration remains under #494.

## Decisions

Instrument the fallback before later providers install their answers. Reuse the addon source filter and collect unique API names without arguments. Recover a named namespace helper when LuaJIT removes its frame and the call site retains a distinct field name. Keep chosen values separate from calls that returned nothing. Apply the existing PARTIAL threshold to both reporting paths.

## Risks / Trade-offs

Callers removed by tail-call optimization can be ambiguous. Direct helpers should retain a local result when source attribution matters. A missing flag does not establish that every simulator answer matches the game.
