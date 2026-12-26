"""The server rule sheets keep their form, name their sources and hold no code (tools/server-rules/README.md)."""
from pathlib import Path
import re
import unittest

SHEETS = Path(__file__).resolve().parent / "server-rules"
SECTIONS = ["Request", "Checks", "Success", "Client view", "Limits and timing", "Races", "Not settled", "Sources"]
LISTS = re.compile(r"\[([A-Z]\d*(?:, ?[A-Z]\d*)*)\]")  # [V1] or [V1, C2] or [V]


def problems(text):
    found = []
    heads = re.findall(r"^## (.+)$", text, re.M)
    if set(SECTIONS) - set(heads) or [h for h in heads if h in SECTIONS][:6] != SECTIONS[:6]:  # a sheet can hold more than one flow
        found.append("sections missing or out of order")
    if re.search(r"^\s*(```|~~~)", text, re.M):
        found.append("code block")
    if re.search(r"\w::\w|\w->\w|\b[CS]MSG_|^.*[;{]\s*//", text, re.M):
        found.append("source code")
    if re.search(r"/Users/|/home/|/private/", text):
        found.append("personal path")
    body, _, sources = text.partition("\n## Sources\n")
    listed = set(re.findall(r"\b[A-Z]\d*\b", sources))
    listed |= {tag[0] for tag in listed}  # [V] alone means that whole source
    missing = {tag.strip() for tags in LISTS.findall(body) for tag in tags.split(",")} - listed
    if missing:
        found.append("no source for " + ", ".join(sorted(missing)))
    if not listed:
        found.append("no sources")
    return found


class ServerRules(unittest.TestCase):
    def test_each_sheet_keeps_the_form(self):
        sheets = sorted(p for p in SHEETS.glob("*.md") if p.name != "README.md")
        self.assertGreaterEqual(len(sheets), 15)
        self.assertEqual({p.name: found for p in sheets if (found := problems(p.read_text(encoding="utf-8")))}, {})

    def test_the_index_names_each_sheet(self):
        index = (SHEETS / "README.md").read_text(encoding="utf-8")
        for path in SHEETS.glob("*.md"):
            if path.name != "README.md":
                self.assertIn(f"]({path.name})", index)

    def test_a_planted_fault_is_found(self):
        good = "# X\n" + "".join(f"## {s}\nA rule [V1].\n" for s in SECTIONS)
        self.assertEqual(problems(good), [])
        self.assertIn("code block", problems(good.replace("A rule", "```\nA rule", 1)))
        self.assertIn("source code", problems(good.replace("A rule", "Player::Buy", 1)))
        self.assertIn("no source for V2", problems(good.replace("[V1]", "[V2]", 1)))
        self.assertIn("sections missing or out of order", problems(good.replace("## Races\n", "")))


if __name__ == "__main__":
    unittest.main()
