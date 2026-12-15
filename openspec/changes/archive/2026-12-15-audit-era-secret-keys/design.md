## Context
Era 71313 FrameScriptDocumentation defines SetTableSecurityOption and DisallowSecretKeys as option 1. Its census agrees. No direct timing observation exists.

## Goals
Identify retained keys on marked tables without changing table identity or exposing secret data.

## Decisions
Reuse the weak registry and raw traversal. Preserve per-client names and default reporting.

## Risks
The audit sees final state only. It cannot identify removed keys or reads.

## Non-Goals
Native access enforcement and other options remain open in #864.
