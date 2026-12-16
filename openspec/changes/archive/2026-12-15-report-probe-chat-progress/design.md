## Decisions
Use the same build and profile rules as the readiness report. Pair chat events and first-window lines in arrival order within a frame. Exclude CTProbe feedback and bound both queues. Retry failed hook setup on the next play command.

## Non-Goals
The previous log cannot establish why the two live observations were missing (#910). Chat filters and unrelated same-frame lines can still affect pairing. Keep native verification separate from offline replay (#900).
