## Context
FrameScript and RestrictedActions declare SecureHooksAllowed=false on both clients. The original signatures omitted that evidence.

## Goals
Reject explicitly prohibited targets before wrapping the function. Keep unrelated addon methods hookable.

## Decisions
Use the existing generator and census intersection. Keep format 1 and add optional metadata in revision 2. Match version and build before applying it. Compare original owner, key and function identity. The hook inventory reports blocked targets as missing with the declared reason.

## Risks
No permission can be inferred from a missing declaration. Stale or older signatures retain previous behavior.

## Non-Goals
Dynamic hook restrictions remain unverified under #547. Native error messages and live confirmation remain under #494.
