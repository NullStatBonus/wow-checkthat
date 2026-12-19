# Design

## Context

A passing assertion, a read of a missing global and an absent provider are separate observations. None alone establishes the fallback.

## Goals / Non-Goals

Explain only the declared scenario on the selected client. Preserve the existing saved variable exception, mock rules, strict failures, negative controls and historical inputs. Keep feature-specific test authoring in the consuming addon.

## Decisions

- Add an optional expectedAbsent map beside checks. Require exact global names and existing required assertion labels.
- Cross-check both bundled client surfaces and the active TOC. Require missing optional dependencies and deny unknown symbols. Record reviewed aliases and historical probes independently of declarations.
- Check the actual nil read before the assertion, reject observed presence across loads, and keep unexplained reads from another test. Retain raw diagnostics.
- Reuse evidence in the same plan's offline block only for the same client, build and TOC. Negative controls execute with the same checks.

## Risks / Trade-offs

A label describes a fallback. Tests and reviewers still own its meaning. New aliases and retired symbols require separate review. No evidence can confer live client credit.
