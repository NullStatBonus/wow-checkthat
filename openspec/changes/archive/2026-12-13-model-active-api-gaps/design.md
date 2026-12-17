## Context

Both clients expose these calls. Forever adds a favor preview.

## Decisions

Use existing storage locations, independent quest records and the path resolver. Clear stale pickups on storage replacement. Allow durations to share a manual clock.

## Non-Goals

Server payouts, native timing and shipped asset catalogs remain outside these models. Track evidence under #619, #600, #582 and #636.

## Risks

Native clock resets, split locations and malformed markup need live evidence. Preserve explicit assumptions in contracts.
