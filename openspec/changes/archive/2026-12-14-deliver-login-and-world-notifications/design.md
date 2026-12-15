## Context
The generated event contracts define payloads. Stock alert and binding listeners wait for multiple signals.

## Goals
Deliver notifications from observable state changes on each supported client.

## Decisions
Schedule rendering after the first positive frame. Explicit delivery consumes the notification. Reuse ctx.state for world timers and the pet journal. Compare companion membership by spell ID. Preserve the eligibility checks in stock slash handlers.

## Risks
The order of binding load and render events is simulated. Fixtures supply dismissal delay and survey outcomes.

## Non-Goals
Further event, API and loader work remains under #545, #547 and #753.
