## Context
The pinned Forever bank documentation declares one numeric slot and synchronous delivery. The client census distinguishes character and account tabs. No measurement maps a tab to the event slot.

## Goals
Let a handler observe changed state and the exact supplied slot once per transition.

## Decisions
Bind an optional positive integer to a character tab in the bag snapshot. Reuse the setter and preserve existing behavior without the field. Reject malformed mappings before installing the snapshot.

## Risks
The trigger and mapping are simulated. The probe records offline delivery only.

## Non-Goals
Live confirmation remains in #494. Other bank and event gaps remain in #545.
