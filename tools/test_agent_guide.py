"""Tests for the Markdown visual setup guide validator."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from build_agent_guide import validate


SOURCE = """# Setup guide

![banner](banner.png)
[Navigation](README.md)

---

Intro text.

## Requirements

- Install **Python**.
- Run `ct --help`.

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
"""


class AgentGuide(unittest.TestCase):
    def test_validator_accepts_valid_markdown_guide(self):
        sections = validate(SOURCE)
        for name in ("Claude Code", "Codex", "Antigravity (agy)", "Requirements", "Verify the setup"):
            self.assertIn(name, sections)

    def test_validator_rejects_bad_structure_and_unsafe_links(self):
        with self.assertRaisesRegex(ValueError, "level 1 heading"):
            validate("No heading\n")
        with self.assertRaisesRegex(ValueError, "Unclosed fenced block"):
            validate(SOURCE + "\n```sh\nunclosed\n")
        with self.assertRaisesRegex(ValueError, "Unsafe link scheme"):
            validate(SOURCE + "\n[Unsafe](javascript:alert)\n")
        with self.assertRaisesRegex(ValueError, "Duplicate section"):
            validate(SOURCE + "\n## Codex\nagain\n")
        with self.assertRaisesRegex(ValueError, "needs Claude Code"):
            validate(SOURCE.replace("## Codex", "## Other"))

    def test_published_guide_is_markdown_only_with_all_agent_instructions(self):
        docs = Path(__file__).resolve().parents[1] / "docs"
        md = (docs / "visual-setup.md").read_text(encoding="utf-8")
        validate(md)
        self.assertFalse((docs / "visual-setup.html").exists(), "docs/visual-setup.html should stay retired")
        for command in ("claude", "codex", "agy"):
            self.assertIn(command + " mcp add", md)
            self.assertIn("AGENT=" + command, md)

    def test_cli_validates_without_writing_html(self):
        script = Path(__file__).with_name("build_agent_guide.py")
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "source.md"
            output = Path(tmp) / "guide.html"
            source.write_text(SOURCE, encoding="utf-8")
            done = subprocess.run([sys.executable, str(script), str(source), str(output)],
                                  capture_output=True, text=True, check=True)
            self.assertFalse(output.exists(), "CLI must not generate an HTML file")
            self.assertIn("Markdown-only", done.stderr)


if __name__ == "__main__":
    unittest.main()
