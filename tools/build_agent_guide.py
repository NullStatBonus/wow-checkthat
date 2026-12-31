#!/usr/bin/env python3
"""Validate the Markdown visual setup guide (Claude Code, Codex, and Antigravity sections).

The visual setup guide is Markdown-only (`docs/visual-setup.md`). This tool never writes
an HTML file, even if invoked with a legacy output path argument.
"""
import argparse
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit


AGENTS = (
    "Claude Code",
    "Codex",
    "Antigravity (agy)",
)

LINK = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")


def validate(source):
    """Validate structure, fenced code blocks, link schemes, and required agent sections."""
    lines = source.splitlines()
    if not lines or not lines[0].startswith("# "):
        raise ValueError("Guide must begin with a level 1 heading")
    try:
        start = lines.index("---") + 1
    except ValueError:
        start = 1

    sections = {"": []}
    section = ""
    fenced = False
    for lineno, line in enumerate(lines[start:], start=start + 1):
        if line.startswith("```"):
            fenced = not fenced
            sections[section].append(line)
            continue
        if not fenced and line.startswith("## "):
            section = line[3:].strip()
            if section in sections:
                raise ValueError(f"Duplicate section: {section}")
            sections[section] = []
            continue
        if not fenced:
            for _, url in LINK.findall(line):
                scheme = urlsplit(url).scheme.lower()
                if scheme not in ("", "http", "https", "mailto") or url.startswith("//"):
                    raise ValueError(f"Unsafe link scheme on line {lineno}: {url}")
        sections[section].append(line)

    if fenced:
        raise ValueError("Unclosed fenced block")
    missing = [name for name in AGENTS if name not in sections]
    if missing:
        raise ValueError("Guide needs Claude Code, Codex and Antigravity (agy) sections")
    return sections


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path,
                        default=Path(__file__).resolve().parents[1] / "docs" / "visual-setup.md",
                        help="Markdown visual setup guide to validate")
    parser.add_argument("legacy_output", nargs="?", type=Path,
                        help="ignored legacy HTML output argument; no HTML file is written")
    args = parser.parse_args(argv)
    validate(args.source.read_text(encoding="utf-8"))
    if args.legacy_output is not None:
        print("CheckThat visual setup guide is Markdown-only; skipping HTML output "
              f"{args.legacy_output}.", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
