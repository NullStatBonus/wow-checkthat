# Security Policy

## Trust model

CheckThat runs in two distinct environments with different security boundaries:

1. **In-game addon (`CheckThat/` in World of Warcraft):**
   - Imported `!CT1!` plan strings are **data only** and are **never executed as Lua code**.
   - Plan commands, copy boxes, and macros come from an explicit allow list (shared safe commands plus prefixes owned by the addon under test); `/run`, `/script`, `/dump`, `/console` (other than `scriptErrors`), and `/macro` are always rejected.
   - `LibDeflate` decompression enforces a strict output size limit (`CheckThat patch` in `CheckThat/Libs/LibDeflate/LibDeflate.lua`) to guard against decompression bombs in pasted import strings.
   - CheckThat never automates protected game input.

2. **Local CLI and offline test tools (`tools/ct.py`, `ct test`, `ct offline`, `ct coverage --harness`):**
   - Running `ct test`, `ct offline`, `ct check`, `ct check-plan`, `ct verify-addon`, `ct mutate`, or `ct coverage --harness` executes the target addon's Lua code and test/hooks files locally under LuaJIT with your user permissions.
   - **Only run offline test tools against addons, test files, and hooks files that you trust.**
   - `ct test` saved-variables files (`savedVariablesFile`) and `ct collect` / `ct sv2json` parse `SavedVariables/*.lua` as data without executing arbitrary code, and reject Lua bytecode files.
   - `ct collect` validates run IDs so collected files cannot escape the destination evidence directory.

## Player data and privacy

- Keep raw `SavedVariables/*.lua` files, unredacted `/ct log` output, character names, chat logs, and private screenshots out of Git repositories and public GitHub issues.
- Before sharing recordings (`ct recordings`) or saved-variables fixtures, review exported JSON and Lua files to verify no personal names or private text remain.

## Reporting a vulnerability

Please **do not** report security vulnerabilities through public GitHub issues.

Use [GitHub Security Advisories](https://github.com/NullStatBonus/wow-checkthat/security/advisories/new) on `NullStatBonus/wow-checkthat` to report a vulnerability privately. Include:

- A clear description of the vulnerability and affected component (in-game addon, CLI, parser, browser preview, or packaging)
- Minimal reproduction steps or proof-of-concept input
- CheckThat version or commit SHA and OS/client details

We will acknowledge receipt and work with you on a fix and coordinated disclosure.
