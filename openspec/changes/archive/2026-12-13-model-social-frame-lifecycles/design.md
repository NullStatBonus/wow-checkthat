## Context

The two clients share social scripts but differ in party frame layout, menu identity and listing controls.

## Goals / Non-Goals

Exercise state transitions offline. Leave native rendering and protected effects (#747), voice transport (#652), listing server responses (#696) and disabled recruitment (#651) outside this work.

## Decisions

Use the captured stock frame names to bind controls lazily. Read GlueXML templates after in-game files. Compare old and new extraction on both tracks and update only the affected Forever template. Keep separate selected and saved role fixtures with explicit no-result support.

## Risks / Trade-offs

Static source checks establish what the UI requests. Role persistence and acceptance rules are simulator assumptions. Server actions and audio remain unverified.
