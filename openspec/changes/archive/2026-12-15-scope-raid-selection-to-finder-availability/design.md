## Context
Era omits RaidFinder and reports it disabled. Forever enables it. The shared queue updater still requests locks on Era.

## Goals
Keep the selection query in scope whenever the gate is enabled, uncertain or from another build.

## Decisions
Use exact name matching and the existing raid finder gate. Retain all shared lock, role and queue operations.

## Risks
Future captures may enable the finder. Deferral confers no fidelity credit.

## Non-Goals
Live selection behavior remains unverified under #547. Role tuple evidence remains under #770.
