## Decisions

Use the existing event observer for callbacks reached from the registry frame. Follow the standalone registry and the pinned stock callback enumerator. Direct registry notifications carry no game event credit (#979).

Record mock outcomes separately without recording payloads (#976). Recover the active secure target or script when a Lua tail call removes its frame (#978, #980). Keep timer registration metadata per queue entry during a trace. A cancelled timer contributes no execution.

Use the existing stock mode function for scoped finder checks. Preserve explicit queue fixtures and the established non-raid queue ID lookup. The standalone role check uses the existing role update query (#977).

## Risks

Pinned callback sources and bound closure layouts can change. Exercise existing registrations, plain and bound callbacks, direct calls and mixed test and addon ownership on both tracks. Reject API credit from mocks and unverified payloads.

## Non-Goals

The return contract of GetLFGRoleUpdateMember, the native trigger of the four residual events and the four widget effects remain open in #841, #545 and #879. No new player collection or feature activation. A trace does not grant native coverage (#974).
