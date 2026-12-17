# Design

## Context

An Era 11509 consumer uses both teams after a score update. An independent Forever bank experiment used one handler for two notifications.

## Goals / Non-Goals

Detect lost refreshes and reversed teams. Native timing and live score values remain open in #545 and #982.

## Decisions

- Exercise listeners inside the existing offline harness. Keep asymmetric team data in the test and keep the two-zero default visible.
- Check bank state and the number of deliveries before injecting the legacy event. Injection cannot rescue a broken purchase path.

## Risks

An addon can receive the right callback with the wrong state. Check observable results inside the handler. Retain native evidence limits.
