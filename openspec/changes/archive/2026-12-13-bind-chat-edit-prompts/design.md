## Context
The census names the edit box prompt. The XML gives it a parent key before the Lua script initializes the voice window.

## Goals / Non-Goals
Run the existing source handlers and use the existing voice state. Audio capture and speech recognition stay outside the harness.

## Decisions
Resolve named regions through the lazy frame lookup before the late pass. Preserve custom prompts and existing event scripts. Install the XML event binding only after the source initializer loads.

## Risks / Trade-offs
The handler receives shared startup events. Check existing startup and chat tests alongside mute transitions.
