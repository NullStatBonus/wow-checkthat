## Context

Both clients use a separate alternate power index. Their XML templates bind handlers that a child inventory cannot express.

## Goals / Non-Goals

Exercise resource changes and ready states. Leave remaining census gaps (#547), detailed power and stat calibration (#608) and recycled compact frame verification (#747) open.

## Decisions

Use optional per-unit power records and preserve primary fields. Attach missing handlers during template creation so local UI functions retain their own behavior. Keep realm checks scoped to groups.

## Risks / Trade-offs

Synthetic events cannot prove server or rendering behavior. Packaged pill allocation has an offline safety limit. Counter timing and role layouts depend on client source.
