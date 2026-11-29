## Why

An addon keeps a `CheckThat integration:` stamp in its `AGENTS.md`. The contract stays current only when someone remembers to compare that stamp with docs/agent-integration.md. Nothing checks it (#336).

## What Changes

- `ct validate` and `ct doctor --tools` warn when the stamp in the nearest `AGENTS.md` or `CLAUDE.md` is older than the toolkit's contract. The warning names each number that is behind and the contract URL.
- The toolkit keeps its own contract numbers in one table, `ct.CONTRACT`. The `AgentContract` test checks it against the contract block and the code.
- The exit code of both commands stays the same.

## Impact

- Tools only (`tools/ct.py`). No addon code, so no version bump.
- Docs: `docs/authoring-plans.md`, `docs/agent-integration.md` (procedure text only: no rule changes, so `doc` stays 5).
