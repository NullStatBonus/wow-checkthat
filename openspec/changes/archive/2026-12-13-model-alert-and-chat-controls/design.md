## Context

A single shared method can back many buttons. Counting each derived button independently can hide a shared failure.

## Goals / Non-Goals

Use fixture state for controls on both clients and container mixins on Forever. Native audio, protected actions and screen rendering remain outside these models. Related issues include #547, #693, #694, #613, #747, #703, #679 and #750.

## Decisions

Install models where census functions need implementations. Retain working source handlers and share public state with callbacks that would otherwise read private copies. Use the existing clock and regenerate inherited methods by source identity.

## Risks / Trade-offs

Shared implementations amplify errors. Test state transitions on concrete controls and compare inventory classifications in both modes.
