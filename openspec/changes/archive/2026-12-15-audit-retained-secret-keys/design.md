## Context
The Forever aura container uses DisallowSecretKeys. LuaJIT cannot reproduce all native table access checks.

## Goals
Catch observable violations without changing identity, disclosing keys or calling addon metamethods.

## Decisions
Register marked tables weakly within the client. Iterate raw keys against the existing secret proxy registry at clean checks. Keep ordinary keys and secret values independent.

## Risks
Transient violations disappear before inspection. Keep the defaulted call in fidelity reports.

## Non-Goals
Native read and write restrictions, Era semantics and additional options remain under #864.
