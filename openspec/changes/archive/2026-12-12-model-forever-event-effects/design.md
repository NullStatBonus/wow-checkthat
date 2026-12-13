## Context

The Forever UI registers independent handlers in Shared, Mainline and Camelot with additional Hardcore behavior. Some delegates depend on load-on-demand modules. The two clients share most panel geometry and action bar behavior.

## Goals / Non-Goals

Resolve callback bodies, preserve nil-bearing arguments, track pending confirmations and surface incomplete effects. Remaining delegate behavior and load order belong to #748. Gamepad focus remains under #746. Secure panel behavior and rendered placement remain under #627 and #503. Native camera refresh remains under #643.

## Decisions

- Bind dispatch to active fixture objects where isolated source captures stale dependencies. Keep missing UI features visible as failures.
- Attribute empty and defaulted calls made directly within event handlers and omit their arguments. Preserve ordinary addon attribution.
- Share the panel manager's active slots and reentrancy guard. Use the viewport for unsized root dimensions. Scale first and reflow panels after slot changes.
- Use nil to represent the lack of a resurrection offer because both client scripts test truthiness. Explicit fixture data supplies an offerer's name and flags.

## Risks / Trade-offs

Generated documentation marks the offerer non-null. Both source trees branch on its absence. The nil result remains a simulation decision pending direct observation. Handler coverage does not prove the availability of every delegate, protected action or rendered result.
