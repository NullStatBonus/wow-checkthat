## Context
The Classic family TOC selects StaticPopupSpecial.lua. Other dialog files supply registry rows.

## Goals / Non-Goals
Reuse the stock methods and the existing special popup stack. Server delivery and rendering stay outside the simulator.

## Decisions
Scan only the special script for exported methods within this addon. Bind the XML lifecycle and buttons after source installation.

## Risks / Trade-offs
The dialog requires the captured child hierarchy. Exercise both buttons against the installed frame.
