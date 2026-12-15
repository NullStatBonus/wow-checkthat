## Decisions

Keep the existing default handler diagnostic. If none exists, report the first secure callback error across all client loads. Successful callbacks keep their return values.

## Non-Goals

Ordinary test opt-outs, handler dispatch and client behavior stay unchanged (#903).
