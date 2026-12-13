## Context

Classic Era and Forever share controls with different roster layouts and focus handling.

## Goals / Non-Goals

Preserve client-specific callbacks and caller data. Leave real search services (#642), native layout (#503), map interaction (#701) and voice connectivity (#740) outside these models.

## Decisions

Replace only generated methods. Run the same fixtures with local UI source to check transitions. Bind unit position callbacks after template children exist.

## Risks / Trade-offs

Fixture events establish local state changes only. Missing Era overflow text requires a supplied formatter in the test.
