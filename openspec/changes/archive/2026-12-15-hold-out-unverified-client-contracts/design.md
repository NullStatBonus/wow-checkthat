## Context

A census proves presence. Addon authors also need evidence that their tests distinguish unknown answers and simulated events.

## Goals

Keep all unverified calls visible to the confidence gate. Require an explicit source for injected event checks.

## Decisions

Use synthetic files with the existing addon runner. Check all names in each report and reject HIGH on fallback use. Verify the same event sequence twice with different source requirements.

## Risks

An obsolete expectation can hide progress. Replace its fallback check with verified behavior when a provider gains support.

## Non-Goals

Native measurements stay in #494. Unused catalog events stay separate in #877.
