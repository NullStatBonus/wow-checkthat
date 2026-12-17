## Context
Era records finder requests while Forever can update a local queue. Both providers count as modeled.

## Goals
Distinguish reviewed intent and outcomes without changing live evidence or the coverage denominator.

## Decisions
Qualify only matching providers and leave other scopes blank. Count active and deferred entries separately. Tail-call the Era request helper so the confidence collector can see the addon caller.

## Risks
A new provider requires review. An inventory test checks the registered providers against both clients.

## Non-Goals
Remaining provider reviews and live evidence calibration stay under #547 and #494.
