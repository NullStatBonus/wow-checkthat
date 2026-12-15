## Context
Both clients expose the cinematic override and frame text APIs. The Forever capture shows a disabled Trading Post and its panel excludes Camelot.

## Goals
Make local calls observable without moving the mouse, running matchmaking or writing a diagnostic file.

## Decisions
Use supplied resistance pairs and independent display flags. Bound local text by an explicit byte budget. Keep actual queue membership separate from requests. Defer only the vendor-specific callback when the matching build reports the feature unavailable.

## Risks
The buffer capacity and overflow policy are test choices. Queue requests rely on historical caller signatures.

## Non-Goals
Native crash behavior, live services and activation of disabled features stay outside this change (#545, #547).
