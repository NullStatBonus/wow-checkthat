# Design

## Context

The cumulative CTProbe table omits listeners with no observations. Replaying it cannot identify which delivery followed a particular player check (#981).

## Goals / Non-Goals

Keep the latest opt-in window across reload and show evidence quality on both clients. Trigger conditions remain open in #545 and #974. Avoid automatic actions, addon payload values and unbounded session history.

## Decisions

- Replace one window per build when listening starts. Repeated on commands keep the active window. Preserve the cumulative data for existing tools.
- Record registration outcomes separately. Count related signals from the Era bank, honor and quest UI and Forever bank tabs. A related callback supplies context only.
- Make session comparison explicit. Reuse the type comparison for observed events and reject inconsistent inputs before output. Report a nonzero result for empty, incomplete or mismatching windows.

## Risks

A quiet listener can reflect ordinary play. Reports preserve that ambiguity. A new window replaces the previous session summary, so save a copy before collecting a separate check.
