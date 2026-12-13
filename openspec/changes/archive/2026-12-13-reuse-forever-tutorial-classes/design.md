## Context

The initial source pass precedes the class factory. A second factory would give addons and tutorials incompatible class identities.

## Goals / Non-Goals

Use the existing factory and leave existing classes in place. Disabled Trading Post flows and remaining census gaps stay under #547.

## Decisions

Index five files in TOC order and run their definitions in a separate late sandbox after the class factory initializes. Use the exported global name even when the constructor uses a different name. Track source methods separately from factory methods. Leave startup to the scenario.

## Risks / Trade-offs

An empty callback can be a valid extension point. Keep it outside the modeled count. Test registration, flag handling, class identity, watcher transitions and provider names.
