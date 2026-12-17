## Context
Provider-specific callbacks omitted some calls tracked by #874.

## Goals
Use the same client and provider evidence for both reports. Preserve test setup exclusions.

## Decisions
Load the reviewed rows once. At installation wrap only matching request providers. Report the name through the existing caller filter and tail-call the provider so it can still report unsupported arguments.

## Risks
A rejected request also receives the ceiling. Existing diagnostics still identify unsupported calls.

## Non-Goals
Service acceptance and live calibration remain separate under #494.
