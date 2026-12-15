## Decisions
Pass the loaded group factories from the late UI environment to the template. Keep them private as specified by the secure TOC. The group manager retains ownership by public instance ID, releases stale frames and acquires replacements from the simulator. Only the group script receives an identity function for public fixture IDs. Boxed keys remain subject to the map guard.

## Non-Goals
This does not establish native secret handling or change either client's table security attribution (#864). Private auras, layout and painting still need client evidence.
