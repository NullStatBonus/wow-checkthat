## Context
The measured builds differ in prelogin restrictions, map metadata and texture data.

## Goals
Catch drift with the original probe readers and synthetic character inputs.

## Decisions
Use the probe TOC for load timing. Compare city coordinates within 0.001 yard. Prefer recorded atlas rows and accept false for explicitly missing unrecorded names. Derive elementName from the recorded key when omitted. Combine distinct gossip scenes across sessions only after checking build provenance.

## Risks
Device settings vary. A missing recording alone cannot establish that an atlas is absent. The atlas probe captures field presence but omits the element name value.

## Non-Goals
Invalid secret query argument validation remains under #635. Native rendering and additional gossip variants require separate evidence under #494.
