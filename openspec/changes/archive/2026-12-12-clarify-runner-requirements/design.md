## Context
The last complete reload interval in each client capture agrees with the runner.

## Goals / Non-Goals
Keep the existing requirements and scenarios. Cover the shared modeled events without expanding the event simulator.

## Decisions
Preserve the requirement titles and place detailed rules next to the scenarios that exercise them. Record only event names, normalized arguments and login booleans. Compare the middle session between two reloads to include both startup and shutdown.

## Risks / Trade-offs
Binding updates vary between sessions. The comparison covers only the events the runner dispatches. Raw captures stay outside Git.
