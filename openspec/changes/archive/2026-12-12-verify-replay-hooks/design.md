## Context

Ordinary replay tests negative paths and historically checks trace coverage across clients.

## Goals / Non-Goals

Run the same trusted setup for full and focused verification. Keep ordinary exploratory replay available.

## Decisions

An explicit hook path is resolved from the caller's directory. Only verification opts into checking records, including automatic authorship. Pass the actual interface to the harness. Never discover scripts from plan data.

## Risks / Trade-offs

Lua hooks have local file access. Use trusted hooks only. A passing synthetic replay establishes plan flow and cannot replace live observations.
