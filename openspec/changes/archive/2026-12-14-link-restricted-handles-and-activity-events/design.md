## Context

Both revisions ship restricted infrastructure. Their event arguments and available services differ.

## Goals

Reuse stock tables, preserve the fallback and expose state changes through addon callbacks.

## Decisions

Check the complete registry before installation. Keep fixture data local to the client. Use generated signatures and loaded consumers to test payloads.

## Risks

Server response timing and native ranking remain unmeasured. Explicit inputs select outcomes.

## Non-Goals

Live event timing (#545), native eligibility (#547) and further secure execution support (#753).
