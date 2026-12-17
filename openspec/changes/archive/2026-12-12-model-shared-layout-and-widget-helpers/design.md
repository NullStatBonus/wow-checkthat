## Context

Stage 2 (#547) prioritizes shared implementations that affect several addons. Packaged helpers need client differences even without a local checkout.

## Goals / Non-Goals

Support observable widget and character state, preserving available source implementations. Leave native rendering, protected actions and unmeasured value notifications outside the verification claim (#547, #702). Game event and nested gamepad callbacks remain open in #746. Camera controls remain in #643.

## Decisions

- Derive button inheritance from final client method identity and exclude overrides. Keep empty client hooks visible as defaults.
- Keep original offsets per anchor so replacing an anchor does not apply an old displacement. Restore offsets on disable according to the client.
- Dispatch status bar changes after comparing the old and new state. Use shared layout calculations and refresh cached bounds after parent movement.
- Use public character state for live callbacks where the source loader has private data. Read reward arrays directly to avoid guessed frame warnings.
- Guard the packaged control tables within the existing inventory probe to avoid more client starts.

## Risks / Trade-offs

The simulator approximates route textures and typography. Client callbacks can fail after a partial update. Check script delivery and state together, and keep the full path inventory separate from the addon usage threshold.
