#!/usr/bin/env python3
"""Build the local HTML setup guide from the standalone Markdown source."""
import argparse
import html
import re
from pathlib import Path
from urllib.parse import urlsplit


AGENTS = {
    "Claude Code": "claude",
    "Codex": "codex",
    "Antigravity (agy)": "agy",
}

STYLE = """
:root{color-scheme:dark;--bg:#10151b;--panel:#161e27;--border:#344352;--dim:#a7b3c1;--text:#edf2f7;--accent:#81e7d6;font:16px/1.65 system-ui,sans-serif;color:var(--text);background:var(--bg)}
*{box-sizing:border-box} body{max-width:900px;margin:0 auto;padding:40px 28px 70px}
h1,h2,h3{line-height:1.25;margin:1.5em 0 .6em} h1{font-size:clamp(1.8rem,4vw,2.7rem);letter-spacing:-.04em;margin:0 0 20px}
h2{font-size:1.3rem;letter-spacing:-.015em} h3{font-size:1.05rem}
p{margin:0 0 1em} a{color:var(--accent);text-underline-offset:.17em;overflow-wrap:anywhere}
a:focus-visible,button:focus-visible{outline:3px solid var(--accent);outline-offset:3px}
ul{padding-inline-start:1.5em} li{margin:.4em 0}
code{font: .88em/1.6 ui-monospace,SFMono-Regular,Consolas,monospace}
p code,li code{background:#23313f;padding:.12em .24em;border-radius:.25em;overflow-wrap:anywhere}
pre{background:#0c1117;border:1px solid var(--border);border-radius:9px;padding:14px 16px;overflow:auto;margin:1em 0;color:#dff1eb}
pre code{white-space:pre}
.agents{margin:2rem 0;border:1px solid var(--border);border-radius:12px;background:var(--panel);padding:12px 20px 20px}
[role=tablist]{display:flex;gap:8px;flex-wrap:wrap;padding:4px 0 12px;border-bottom:1px solid var(--border)}
[role=tab]{border:1px solid transparent;border-radius:8px;background:transparent;color:var(--dim);font:inherit;font-weight:600;cursor:pointer;padding:9px 16px}
[role=tab]:hover{background:#24303b;color:var(--text)}
[role=tab][aria-selected=true]{background:var(--accent);color:#10221f}
[role=tabpanel]>h2{margin-top:1.3rem}
[hidden]{display:none!important}
@media(max-width:500px){body{padding:24px 16px 48px}.agents{padding:10px 12px 16px}[role=tab]{padding:7px 10px}}
"""

SCRIPT = """
(() => {
  const group = document.querySelector('.agents');
  const list = group.querySelector('.tablist');
  const tabs = Array.from(list.querySelectorAll('button'));
  const panels = tabs.map(tab => document.getElementById(tab.dataset.panel));
  list.setAttribute('role', 'tablist');
  list.setAttribute('aria-label', 'Coding agent');
  tabs.forEach((tab, i) => {
    tab.setAttribute('role', 'tab');
    tab.setAttribute('aria-controls', panels[i].id);
    panels[i].setAttribute('role', 'tabpanel');
    panels[i].setAttribute('aria-labelledby', tab.id);
    panels[i].tabIndex = 0;
  });
  function select(index, focus) {
    tabs.forEach((tab, i) => {
      const active = i === index;
      tab.setAttribute('aria-selected', String(active));
      tab.tabIndex = active ? 0 : -1;
      panels[i].hidden = !active;
    });
    if (focus) tabs[index].focus();
  }
  tabs.forEach((tab, i) => {
    tab.addEventListener('click', () => select(i, false));
    tab.addEventListener('keydown', event => {
      const next = {
        ArrowLeft: (i + tabs.length - 1) % tabs.length,
        ArrowRight: (i + 1) % tabs.length,
        Home: 0, End: tabs.length - 1
      }[event.key];
      if (next === undefined) return;
      event.preventDefault();
      select(next, true);
    });
  });
  select(0, false);
  list.hidden = false;
})();
"""

INLINE = re.compile(r"`([^`]+)`|\*\*([^*]+)\*\*|\[([^\]]+)\]\(([^)]+)\)")


def inline(text):
    """Escape content before adding trusted Markdown subset tags."""
    def token(match):
        code, bold, label, url = match.groups()
        if code is not None:
            return f'<code>{html.escape(code)}</code>'
        if bold is not None:
            return f'<strong>{inline(bold)}</strong>'
        if urlsplit(url).scheme.lower() not in ("", "http", "https", "mailto") or url.startswith("//"):
            return html.escape(match.group(0))
        return f'<a href="{html.escape(url, quote=True)}">{inline(label)}</a>'

    pieces = []
    end = 0
    for match in INLINE.finditer(text):
        pieces.append(html.escape(text[end:match.start()]))
        pieces.append(token(match))
        end = match.end()
    pieces.append(html.escape(text[end:]))
    return "".join(pieces)


def blocks(lines):
    """Convert the source guide's limited block syntax, including literal fences."""
    result = []
    paragraph = []
    items = []
    code = None
    language = ""

    def flush():
        if paragraph:
            result.append(f"<p>{inline(' '.join(paragraph))}</p>")
            paragraph.clear()
        if items:
            result.append("<ul>" + "".join(f"<li>{inline(item)}</li>" for item in items) + "</ul>")
            items.clear()

    for line in lines:
        if code is not None:
            if line == "```":
                lang = f' class="language-{html.escape(language, quote=True)}"' if language else ''
                result.append(f"<pre><code{lang}>{html.escape(chr(10).join(code))}</code></pre>")
                code = None
            else:
                code.append(line)
        elif line.startswith("```"):
            flush()
            language = line[3:].strip()
            code = []
        elif line.startswith("### "):
            flush()
            result.append(f"<h3>{inline(line[4:])}</h3>")
        elif line.startswith("- "):
            if paragraph:
                flush()
            items.append(line[2:])
        elif not line.strip():
            flush()
        else:
            if items:
                flush()
            paragraph.append(line.strip())
    if code is not None:
        raise ValueError("Unclosed fenced block")
    flush()
    return "\n".join(result)


def render(source):
    lines = source.splitlines()
    if not lines or not lines[0].startswith("# "):
        raise ValueError("Guide must begin with a level 1 heading")
    title = lines[0][2:]
    try:
        start = lines.index("---") + 1
    except ValueError:
        start = 1
    sections = {"": []}
    section = ""
    fenced = False
    skip = False
    for line in lines[start:]:
        if skip:
            skip = False
            continue
        if not fenced and line.startswith("<!-- tabs"):
            skip = True
            continue
        if line.startswith("```"):
            fenced = not fenced
        if not fenced and line.startswith("## "):
            section = line[3:]
            if section in sections:
                raise ValueError(f"Duplicate section: {section}")
            sections[section] = []
        else:
            sections[section].append(line)
    if not all(name in sections for name in AGENTS):
        raise ValueError("Guide needs Claude Code, Codex and Antigravity (agy) sections")

    content = [f"<h1>{inline(title)}</h1>"]
    tabs = ''.join(f'<button id="tab-{key}" data-panel="{key}" type="button">{html.escape(name)}</button>'
                   for name, key in AGENTS.items())
    panels = ''.join(f'<section id="{key}"><h2>{html.escape(name)}</h2>{blocks(sections[name])}</section>'
                     for name, key in AGENTS.items())
    emitted = False
    for heading, body in sections.items():
        if heading in AGENTS:
            if not emitted:
                content.append(f'<div class="agents"><div class="tablist" hidden>{tabs}</div>{panels}</div>')
                emitted = True
        else:
            if heading:
                content.append(f'<section><h2>{inline(heading)}</h2>{blocks(body)}</section>')
            else:
                content.append(blocks(body))
    return ("<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>{html.escape(title)}</title><style>{STYLE}</style></head>"
            f"<body><main>{''.join(content)}</main><script>{SCRIPT}</script></body></html>\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_text(render(args.source.read_text(encoding="utf-8")), encoding="utf-8")


if __name__ == "__main__":
    main()
