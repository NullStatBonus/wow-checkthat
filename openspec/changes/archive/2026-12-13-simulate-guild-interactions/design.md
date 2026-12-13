## Context

Classic and Forever load different guild controls. Both use shared bank transaction shapes. Isolated source imports suppress event listeners.

## Goals / Non-Goals

Cover the roster and manager (#706), rename callbacks (#665), bank permissions (#599, #731) and achievement records (#606, #737). Live services and visual rendering remain outside offline claims (#547). Tab purchase settlement and bonus deposit values need more evidence (#599). Unknown achievement reward tuples remain under #606.

## Decisions

Install one event listener with a per-client interaction registry. Route Classic controls through the stock Friends frame. Use virtual ticks for rename responses and contributor lists. Keep bank and personal balances separate and recheck permissions on withdrawal. Preserve existing empty active slots while matching the captured idle shapes.

## Risks / Trade-offs

The simulation uses fixtures for authorization, timestamps, search completion and transaction order. It models ordinary free bag slots. Specialized bag selection and full bank grid rendering remain outside this change.
