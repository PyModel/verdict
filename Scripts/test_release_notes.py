import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from release_notes import release_notes

CHANGELOG = """# Changelog

## [0.3.0](https://github.com/PyModel/verdict/compare/v0.2.0...v0.3.0) (2026-12-02)


### Features

* add a Connection page above the server log ([#28](https://github.com/PyModel/verdict/issues/28)) ([b4144d6](https://github.com/PyModel/verdict/commit/b4144d6))
* **edge:** count downloads <fast> ([#30](https://github.com/PyModel/verdict/issues/30)) ([abc1234](https://github.com/PyModel/verdict/commit/abc1234))


### Bug Fixes

* **menu:** close the menu before opening windows ([#27](https://github.com/PyModel/verdict/issues/27)) ([26a1bc0](https://github.com/PyModel/verdict/commit/26a1bc0))

## [0.2.0](https://github.com/PyModel/verdict/compare/v0.1.0...v0.2.0) (2026-12-01)


### Features

* older feature ([#1](https://github.com/PyModel/verdict/issues/1)) ([1111111](https://github.com/PyModel/verdict/commit/1111111))
"""


class ReleaseNotes(unittest.TestCase):
    def test_sections_get_plain_titles_and_entries_lose_links(self):
        self.assertEqual(
            release_notes(CHANGELOG, "0.3.0"),
            "<h3>New</h3><ul><li>Add a Connection page above the server log</li></ul>\n"
            "<h3>Fixes</h3><ul><li>Close the menu before opening windows</li></ul>\n",
        )

    def test_only_the_requested_version_is_read(self):
        self.assertEqual(release_notes(CHANGELOG, "0.2.0"), "<h3>New</h3><ul><li>Older feature</li></ul>\n")

    def test_a_version_with_only_hidden_entries_gets_a_short_line(self):
        changelog = "## [0.4.0](x) (2026-12-03)\n\n### Features\n\n* **ci:** faster checks ([#9](u)) ([aaaa](u))\n"
        self.assertEqual(release_notes(changelog, "0.4.0"), "<p>Small fixes and improvements.</p>\n")

    def test_text_is_escaped(self):
        changelog = "## 0.5.0 (2026-12-04)\n\n### Bug Fixes\n\n* keep <b> & quotes ([1](u))\n"
        self.assertEqual(release_notes(changelog, "0.5.0"), "<h3>Fixes</h3><ul><li>Keep &lt;b&gt; &amp; quotes</li></ul>\n")

    def test_a_missing_version_is_an_error(self):
        with self.assertRaises(LookupError):
            release_notes(CHANGELOG, "9.9.9")

    def test_a_prefix_version_does_not_match(self):
        changelog = "## [0.3.10](x) (2026-12-05)\n\n### Features\n\n* later ([1](u))\n"
        with self.assertRaises(LookupError):
            release_notes(changelog, "0.3.1")


if __name__ == "__main__":
    unittest.main()
