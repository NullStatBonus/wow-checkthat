## Context
Both pinned dropdown XML files hide the initial lists. The template census flattens nested keys.

## Goals
Match observed callbacks, hierarchy and cooldown tuples.

## Decisions
Reuse the hidden panel list and placeholder metadata. Preserve key lookup and earlier levels.

## Risks
A placeholder without a real widget no longer appears during level 9 traversal.

## Non-Goals
Width and rendered font metrics remain outside this replay (#494).
