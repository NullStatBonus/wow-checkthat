## Context

Stage 2 (#547) compares local UI code with the packaged harness.

## Goals / Non-Goals

Preserve current choices and respond to changing state. Leave native release conditions, full settings panel initialization, rendering and gamepad navigation to #547, #644, #701 and #747.

## Decisions

Use generated placeholders only. Share the decline countdown with summons and cancel the ticker when a dialog is reused. Recheck the current resurrection option by type, ID and usability before use. Keep the existing character simulation responsible for health and events.

## Risks / Trade-offs

Widget fixtures isolate state transitions. Native input, geometry and server timing still require live evidence.
