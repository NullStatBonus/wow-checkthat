## Context
Pinned panels consume distinct values by client. Mail and trade listeners read updated state when notified.

## Goals
Deliver callbacks from state changes and preserve older fixture answers.

## Decisions
Compare bank and trade slots individually. Reuse the simulated clock and zone. Keep inspected honor separate from personal values.

## Risks
Native event order and inspect timing remain unmeasured. Guild banking follows the existing capability gate.

## Non-Goals
Other census and listener gaps remain in #547 and #545. The existing PvP season fixture conflict is tracked in #850.
