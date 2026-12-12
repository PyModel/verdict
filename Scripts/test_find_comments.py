import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from find_comments import html_comments, python_comments, script_comments, xml_comments


class ScriptComments(unittest.TestCase):
    def test_comment_markers_inside_strings_are_text(self):
        self.assertEqual(script_comments('const s = " // example";\nconst t = \'/* x */\';\n'), [])

    def test_comments_right_after_code_are_found(self):
        self.assertEqual(script_comments("x=1;// comment\ny=2;/* c */\n"), [1, 2])

    def test_template_literals_and_their_expressions(self):
        self.assertEqual(script_comments("const u = `http://a/${ {a: 1}.a }//b`;\n"), [])
        self.assertEqual(script_comments("const u = `${f(x) // c\n}`;\n"), [1])

    def test_regex_after_a_keyword_and_whitespace(self):
        self.assertEqual(script_comments("function f(s) { return /[//]/.test(s); }\n"), [])

    def test_regex_at_the_start_of_a_template_substitution(self):
        self.assertEqual(script_comments("const t = `${/[//]/.test(s)}`;\n"), [])

    def test_division_after_postfix_operators(self):
        self.assertEqual(script_comments("const y = x++ / 2; // c\nconst z = x-- / 2; // d\nconst w = ++/a/.source;\n"), [1, 2])

    def test_regex_after_division_and_typescript_assertion(self):
        self.assertEqual(script_comments("const r = a! / /[//]/.source.length;\n"), [])
        self.assertEqual(script_comments("const r = a / /[//]/.source.length; // found\n"), [1])
        self.assertEqual(script_comments("const r = !/[//]/.test(s); // found\n"), [1])
        self.assertEqual(script_comments("const n = a! / 2; // found\n"), [1])

    def test_line_continuations_are_counted(self):
        self.assertEqual(script_comments("const s = 'a\\\nb'; // c\nconst t = `a\\\nb`; // d\n"), [2, 4])

    def test_regex_literals_are_not_comments(self):
        self.assertEqual(script_comments("const r = /\\/\\//g;\nconst q = x.replace(/[/]/, '');\nreturn /a/.test(s);\n"), [])

    def test_division_then_comment(self):
        self.assertEqual(script_comments("const a = b / c; // c\n"), [1])

    def test_block_comment_lines_are_counted(self):
        self.assertEqual(script_comments("/*\n\n*/\nlet a; // c\n"), [1, 4])

    def test_shebang_is_allowed(self):
        self.assertEqual(script_comments("#!/usr/bin/env node\nlet a = 1;\n"), [])


class PythonComments(unittest.TestCase):
    def test_hash_inside_strings_is_text(self):
        self.assertEqual(python_comments('s = " # heading"\n'), [])

    def test_comments_right_after_code_are_found(self):
        self.assertEqual(python_comments("x=1# comment\n"), [1])

    def test_only_a_first_line_shebang_is_allowed(self):
        self.assertEqual(python_comments("#!/usr/bin/env python3\nx = 1\n#!not a shebang\n"), [3])

    def test_untokenizable_source_fails_closed(self):
        self.assertEqual(len(python_comments('s = """open\n')), 1)


class MarkupComments(unittest.TestCase):
    def test_cdata_text_is_not_a_comment(self):
        self.assertEqual(xml_comments("<svg><text><![CDATA[<!--]]></text></svg>\n"), [])

    def test_real_comments_are_found_with_their_line(self):
        self.assertEqual(xml_comments("<svg>\n<text><![CDATA[\n]]></text>\n<!-- c -->\n</svg>\n"), [4])

    def test_malformed_xml_fails_closed(self):
        self.assertEqual(len(xml_comments("<svg><g></svg>")), 1)

    def test_html_attribute_values_are_text(self):
        self.assertEqual(html_comments('<div title="<!--">text</div>\n'), [])

    def test_html_comments_between_cdata_like_script_strings_are_found(self):
        page = '<script>const start = "<![CDATA[";</script>\n<!-- c -->\n<script>const end = "]]>";</script>\n'
        self.assertEqual(html_comments(page), [2])


if __name__ == "__main__":
    unittest.main()
