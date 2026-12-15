## Context
Both pins use required GUID fields where stock handlers can receive a missing value. UnitTokenType is an enumeration in the generated data but the nameplate fixture supplies tokens.

## Goals
Check public field types and expose uncertainty without claiming verified GUID semantics.

## Decisions
Match declarations to the current build. Require integer census evidence for numeric enumeration checks. Exclude UnitTokenType and secret values. Track required nil GUIDs separately by trigger and argument position.

## Risks
A table check cannot verify the contents of a structure. The presence of a string cannot verify GUID format.

## Non-Goals
Live evidence for missing GUIDs remains under #875.
