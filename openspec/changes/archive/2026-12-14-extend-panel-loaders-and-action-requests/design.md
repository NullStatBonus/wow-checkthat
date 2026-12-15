## Context
The pinned clients expose different request handlers. Panel code may be unavailable after its bootstrap script runs.

## Goals
Test successful and denied loads, request state and observed event payloads.

## Decisions
Use stock handlers and explicit fixture ranks. Keep virtual windows opt-in. Keep membership, matches and rewards separate from requests.

## Risks
Native timing, rankings, window rendering and keystone consumption remain unmeasured.

## Non-Goals
Remaining API, callback and loader gaps stay under #547, #545 and #753.
