## Why
Era captures the voice callback but lacks its slash alias and two command strings. The offline loader leaves the callback empty.

## What Changes
Let the pinned function read an explicit pair of voice fixture strings in its own environment. Preserve the unresolved fallback and the client's alias list.

## Impact
Era level 9 with local Blizzard UI source and a voice snapshot. Forever uses its captured strings.
