## Context

Era recipe queries use visible indices. Forever recipe lookups use stable IDs.

## Goals / Non-Goals

Address #571 through #574. Live verification waits until stage 2 implementation is complete.

## Decisions

Reuse existing character fixtures. Index filtered rows separately from stable identifiers and return copies of caller-owned results.

## Risks / Trade-offs

Client source establishes call shapes. Use independent state changes to catch stale lookups and compare classifications after integration.
