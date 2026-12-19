"""Tests for the local agent guide renderer."""
import tempfile
import unittest
from pathlib import Path
from subprocess import run
import sys

from build_agent_guide import render


SOURCE = """# Setup guide

![banner](banner.png)
[Navigation](README.md)

---

Intro <unsafe>.

## Requirements

- Install **Python**.
- Run `ct --help`.

<!-- tabs -->
[Claude](#claude) · [Codex](#codex)

## Claude Code

### Commands

```sh
echo '<hello> & world'
## not a heading
```

## Codex

[Local instructions](setup.md#codex)

## Antigravity (agy)

[Remote instructions](https://example.com/setup)

## Verify the setup

OK.

## Troubleshooting

[Unsafe](javascript:alert)
"""


class AgentGuide(unittest.TestCase):
    def test_renderer_escapes_and_keeps_supported_markup(self):
        output = render(SOURCE)
        self.assertIn("<h1>Setup guide</h1>", output)
        self.assertNotIn("banner.png", output)
        self.assertNotIn("Navigation", output)
        self.assertIn("Intro &lt;unsafe&gt;.", output)
        self.assertIn("<strong>Python</strong>", output)
        self.assertIn("<code>ct --help</code>", output)
        self.assertIn('<h3>Commands</h3>', output)
        self.assertIn('<pre><code class="language-sh">echo &#x27;&lt;hello&gt; &amp; world&#x27;\n## not a heading', output)
        self.assertIn('href="setup.md#codex"', output)
        self.assertIn('href="https://example.com/setup"', output)
        self.assertNotIn('href="javascript:', output)
        self.assertNotIn('href="#claude"', output)

    def test_accessible_tabs_and_default_selection(self):
        output = render(SOURCE)
        self.assertLess(output.index('id="tab-claude"'), output.index('id="tab-codex"'))
        self.assertLess(output.index('id="tab-codex"'), output.index('id="tab-agy"'))
        for name in ("tablist", "tabpanel", "aria-selected", "aria-controls", "aria-labelledby",
                     "ArrowLeft", "ArrowRight", "Home", "End", "select(0, false)", "focus-visible"):
            self.assertIn(name, output)
        self.assertIn('<section id="claude">', output)
        self.assertIn('<section id="codex">', output)
        self.assertIn('<section id="agy">', output)

    def test_packaged_guide_matches_the_published_instructions(self):
        docs = Path(__file__).resolve().parents[1] / "docs"
        md = (docs / "visual-setup.md").read_text(encoding="utf-8")
        self.assertEqual((docs / "visual-setup.html").read_text(encoding="utf-8"), render(md))
        for command in ("claude", "codex", "agy"):
            self.assertIn(command + " mcp add", md)
            self.assertIn("AGENT=" + command, md)

    def test_missing_agent_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "needs Claude Code"):
            render(SOURCE.replace("## Codex", "## Other"))

    def test_cli_writes_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "source.md"
            output = Path(tmp) / "guide.html"
            source.write_text(SOURCE, encoding="utf-8")
            run([sys.executable, str(Path(__file__).with_name("build_agent_guide.py")),
                 str(source), str(output)], check=True)
            self.assertEqual(output.read_text(encoding="utf-8"), render(SOURCE))


if __name__ == "__main__":
    unittest.main()
