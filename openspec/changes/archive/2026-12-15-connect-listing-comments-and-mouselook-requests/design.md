## Context
The listing XML registers the comment field before it installs edit handlers. Neither client passes the comment as a listing argument.

## Goals
Preserve edits across posting, updates, clearing and copying. Keep binding requests local.

## Decisions
Use the existing scrolling edit initializer and one known reference. Update the creation draft on user input only. Record normalized binding keys with optional commands.

## Risks
Native text restrictions and mouselook binding precedence remain unverified.

## Non-Goals
Edit box restrictions are tracked in #865. Other API gaps remain under #547. No input dispatch.
