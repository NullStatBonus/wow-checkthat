## Context

The client sources and census supply command names, constants, locale options and panel behavior.

## Goals / Non-Goals

Use local state and preserve unsupported calls in reports. Arbitrary script execution (#639), full locale support (#640), live display data (#641) and complete panel rendering (#642) remain outside this change.

## Decisions

Load the MIT-licensed Era class library in a fresh local scope. Restrict local-variable diagnostics to addon frames. Route supported console calls through the simulator. Report unsupported locale and display lookups.

## Risks / Trade-offs

Locale coverage depends on input and fixture data. The simulator cannot establish actual graphics output or speech playback.
