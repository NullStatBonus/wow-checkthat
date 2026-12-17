## Context

Both builds expose methods that no sampled addon calls directly. Static references cannot prove live effects.

## Goals

Protect addon-owned tables and distinguish hooks, calls and measured effects.

## Decisions

Use the existing lexical scan and client census. Keep extra usage signals outside weighted coverage. Guard library writes in the sandbox and retain shallow checks for Lua assignments. Test each widget against matching and unrelated receivers.

## Risks

A guarded reference may never run. LuaJIT cannot detect every ordinary write at assignment time. Hook rejection on a frozen owner follows from installing the wrapper through rawset.

## Non-Goals

Native ownership and direct assignments remain in #869, table permissions in #864, widget effects in #879 and scanner limits in #878. Live calibration belongs to #494.
