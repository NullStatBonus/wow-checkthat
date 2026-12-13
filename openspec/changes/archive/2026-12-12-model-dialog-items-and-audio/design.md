## Context

Client API documentation gives signatures. UI callers show how they combine results.

## Goals / Non-Goals

Share current state across legacy and namespaced calls. Client timing, physical devices and rendering remain outside this batch (#621–624).

## Decisions

Reuse level 9 character fixtures and existing call validation. Keep earlier levels unchanged.

## Risks / Trade-offs

Fixture transitions can differ from server behavior. Document assumptions and keep measured observations separate.
