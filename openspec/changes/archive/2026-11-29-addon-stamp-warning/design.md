## Decisions

- **One table.** `CONTRACT` in `tools/ct.py` holds doc, api, plan, offline and ctx. `plan` comes from `PLAN_NEEDS`. `AgentContract` compares every value with the `ct-integration` block, so a drift fails `make test`. The bundle holds neither the contract doc nor the addon's Lua, so the check cannot read them at run time.
- **Search.** From the current folder up to the first folder with `.git` (included), `AGENTS.md` first, then `CLAUDE.md`. The first file with a stamp line decides. The search never leaves the repository, so another project's stamp is never read.
- **Silent without a stamp.** Many plans belong to projects that do not use the contract. A missing stamp prints nothing. A newer stamp prints nothing.
- **Warning, never an error.** `validate` prints it only when the plan is valid, after the other warnings, and the exit code does not change. `doctor --tools` adds an indented `warning:` line to the tools section, which already never changes the exit code.
- **No doc number change.** The contract's rules stay the same. Only the Procedure text says that the tools read the stamp.

## Non-Goals

- Writing or fixing the stamp. An agent still does that by the Procedure.
- Checking what each offline block declares.
