# Design

## Context

An assertion label can remain after its comparison is replaced by a constant. Both the clean suite and the independent toolkit controls still pass. A cached handoff result can also mask contradictory finished observations.

## Goals / Non-Goals

Provide targeted, repeatable checks for submitted addon code and give authors accurate review instructions. Preserve existing test files and results without opt-in. An author-selected defect cannot prove untested behavior. Broader workflow coverage remains under #495. Publication policy stays under #567.

## Decisions

Use an explicit local JSON file with a version, stable fault IDs and client selection. Require an existing scenario and named check. Select exactly one existing mutation operator at the stated Lua source line. Never evaluate manifest text. Exercise an isolated copy via the same addon runner and source requirements. Require the specific check and diagnostic on the requested scenario. Reject stale inputs, unrelated errors and unsupported evidence. Preserve the existing RowCheck controls and report author outcomes separately.

Use the same dependency-aware review list for open and new work. Retain open progress when a finished disagreement blocks its category. Exercise the extracted mutation CLI as a separate package check.

## Risks / Trade-offs

Fault runs take time. Reuse snapshots, limit workers and keep them opt-in. A moved line can still match, but a changed or ambiguous line requires review. A guide cannot resolve conflicting observations by requesting another pass.
