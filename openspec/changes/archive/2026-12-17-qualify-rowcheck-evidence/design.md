# Design

## Context

The toolkit seeds and the pilot faults exercise different code. Checking one checkout path leaves the submitted workflow untested when the pilot moves.

## Goals / Non-Goals

Cover the submitted pilot and distinguish writer versions. No new game data, automatic publication or changes to unrelated addon tests. Tag policy stays separate under #567.

## Decisions

Keep the existing path check. For other RowCheck directories compare the compiled plan with the bundled one. Use the submitted folder for fault injection in temporary copies. Refuse stale mutation sites. Report current writer evidence from complete matching runs only. Allow strict review without changing the default comparison.

## Risks / Trade-offs

An addon name alone could match a different project. A matching writer version cannot identify the installed file contents. Retain the candidate tree, plan digest and writer list.
