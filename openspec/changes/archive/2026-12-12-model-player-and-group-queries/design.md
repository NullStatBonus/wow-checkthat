## Context

Stage 2 issues #663 through #666 cover player, friend, PvP, guild and party calls on both clients.

## Goals / Non-Goals

Keep character records consistent across queries and changes. Live confirmation, server timing and remaining inventory work stay under #547.

## Decisions

Resolve player locations at call time. Keep the Who directory separate from results. Read group permissions, votes and queue state from fixtures. Preserve measured idle behavior.

## Risks / Trade-offs

A fixture can demonstrate an outcome without proving server acceptance. Count these paths as models only.
