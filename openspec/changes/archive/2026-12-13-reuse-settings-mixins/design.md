## Context

The settings sandbox already executes these scripts to collect registration callbacks.

## Goals / Non-Goals

Expose the missing methods without executing the files again. Keep category registration, template availability and panel activation unchanged.

## Decisions

Reuse the sandbox only after the full callback sequence validates. Check the declaring file of each method and replace only untouched generated functions.

## Risks / Trade-offs

An incomplete tree must retain existing fallbacks. Era provides the checkbox mixin without its XML template, so the Era test supplies the receiver explicitly.
