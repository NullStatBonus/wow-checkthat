## Context

Era and Forever both use one-based raid indices and shared flow placement. Their item confirmation paths differ.

## Decisions

Resolve raid roles through the same row as the unit token. Keep channel and speech choices separate. Use explicit sources for spell filters. Follow the picked item or the Forever GUID at commit. Use the existing button getter for the Forever quest Enter callback because the direct button field is missing from the XML hierarchy.

## Non-Goals

Track native layout in #747, chat editor controls in #716, assisted filters in #670 and native item behavior in #619 and #743.

## Risks

The previous zero-based index could have hidden incorrect expectations. Direct native Enter behavior, restrictions and timing remain unverified.
