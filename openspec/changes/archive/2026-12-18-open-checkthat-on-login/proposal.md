# Proposal

## Why

A pre-release addon showed the checklist on every login for a completed run without an explicit end. Its displayed version matches the published build. Track the investigation in #1010.

## What Changes

- Exercise both client TOCs through startup and reload. Check the card and resume message separately from the saved run.
- Record edge cases for review without changing the released behavior.

## Capabilities

### Modified Capabilities

- `test-runner-ux` — Protect the existing distinction between unresolved steps and saved results on login.

## Impact

Offline tests and specification only. No addon, settings, data or integration changes.
