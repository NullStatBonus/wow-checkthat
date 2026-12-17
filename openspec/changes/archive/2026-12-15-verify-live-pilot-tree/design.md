## Context
Private exports and probe files must stay outside public artifacts.

## Goals
Bind the comparison to the Git tree and refuse incomplete pilot evidence.

## Decisions
Extract the committed tree into an empty temporary directory. Accept a fresh report only from a successful child process. Reuse packaged pilot holdouts and check per-step evidence, pending work, probe fields and conflicts. Recheck the tree before emitting an allowlisted summary.

## Risks
A trusted runner establishes provenance. JSON is unsigned. Player exports record the plan digest and target version, not a binary attestation of installed addons.

## Non-Goals
Publishing policy is separate under #567. Wider scenario coverage remains under #497.
