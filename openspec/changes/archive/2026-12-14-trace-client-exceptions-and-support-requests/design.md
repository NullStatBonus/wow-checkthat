## Context

Stock callers supply diagnostic arguments and map pin shapes. The emulator cannot establish server responses from these calls.

## Goals

Expose observable request metadata and preserve fixture state.

## Decisions

Limit the opt-in exception trace to 50 frame counts. Exclude report text and locals. Keep ticket attempts transient. Require the explicit GM role for fixture pin reads.

## Risks

Native delivery and live defaults have no direct measurements.

## Non-Goals

No service calls or account changes. Remaining API gaps stay under #547. Separate pet spellbook reads are tracked in #861.
