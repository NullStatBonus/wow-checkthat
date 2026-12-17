## Context

EventToastManager declares seven adjacent empty methods for inherited mixins. Some children inherit the empty method and others implement it. Custom gossip methods use individual comments.

## Goals / Non-Goals

Recognize only explicit override instructions. Keep unresolved placeholders and intentional feature exclusions separate.

## Decisions

Index declarations by source file, line and method. A group accepts consecutive two-line empty methods on one owner with blank separators. A separate comment can designate a single method. Continue checking the installed function and its empty body.

## Risks / Trade-offs

Formatting changes can end recognition early. A new owner, implementation or unrelated statement stops a group so it cannot absorb unrelated methods.
