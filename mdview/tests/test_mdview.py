"""Run with: python3 -m unittest discover tests"""

import http.client
import os
import sys
import tempfile
import threading
import unittest
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import mdview  # noqa: E402


class RenderTest(unittest.TestCase):
    def check(self, source, *expected):
        result = mdview.render_markdown(source)
        for fragment in expected:
            self.assertIn(fragment, result)
        return result

    def test_table_and_strikethrough(self):
        self.check("|a|b|\n|-|-|\n|1|~~2~~|", "<table>", "<s>2</s>")

    def test_heading_anchors_like_github(self):
        self.check("# A `b`: c & d\n\n# Été\n\n# Été",
                   'id="a-b-c--d"', 'id="été"', 'id="été-1"')

    def test_task_list(self):
        result = self.check("- [ ] todo\n- [x] done\n- plain", "task-list-item")
        self.assertEqual(result.count("<input"), 2)
        self.assertEqual(result.count(" checked"), 1)

    def test_alert(self):
        result = self.check("> [!WARNING]\n> Careful\n\n> plain",
                            "markdown-alert-warning", "Careful", "<blockquote>")
        self.assertNotIn("[!WARNING]", result)

    def test_code_is_highlighted_and_escaped(self):
        self.check("```python\nif a < b: pass\n```", "<span", "&lt;")
        self.check("```unknown\n<b>\n```", "&lt;b&gt;")

    def test_front_matter(self):
        self.check("---\nname: x\n---\n# T", "language-yaml", "<h1")
        self.check("---\n\nText\n\n---\n", "<hr />")

    def test_links(self):
        self.check("[a](../b.md#c)", 'href="../b.md#c"')
        self.check("[a](C:/x/y.md)", 'href="/mnt/c/x/y.md"')
        self.check(r"[a](C:\x\y.md)", 'href="/mnt/c/x/y.md"')
        self.check("[a](file:///C:/x/y.md)", 'href="/mnt/c/x/y.md"')
        self.assertNotIn("href", mdview.render_markdown("[a](javascript:x)"))

    def test_wsl_share(self):
        self.assertEqual(mdview.windows_to_wsl(
            r"\\wsl.localhost\Ubuntu\home\x.md"), "/home/x.md")

    def test_file_names_do_not_become_links(self):
        self.assertNotIn("href", mdview.render_markdown("see README.md"))


class OrgTest(unittest.TestCase):
    def check(self, source, *expected):
        result = mdview.render_org(source)
        for fragment in expected:
            self.assertIn(fragment, result)
        return result

    def test_heading(self):
        self.check("#+TITLE: T\n* TODO [#A] Some /title/ :a:b:\n"
                   "SCHEDULED: <2026-12-17 Thu>\n"
                   ":PROPERTIES:\n:CUSTOM_ID: here\n:END:\ntext",
                   '<h1 id="t">T</h1>', 'id="some-title"', 'id="here"',
                   '<span class="org-todo">TODO</span>', "<em>title</em>",
                   '<span class="org-tag">a b</span>',
                   "&lt;2026-12-17 Thu&gt;", "<p>text</p>")
        self.assertNotIn("CUSTOM_ID", self.check(
            "* A\n:PROPERTIES:\n:CUSTOM_ID: x\n:END:"))

    def test_todo_keywords_of_the_file(self):
        self.check("#+TODO: WAIT(w) | GONE(g)\n* WAIT a\n* GONE b",
                   'org-todo">WAIT', 'org-done">GONE')

    def test_emphasis(self):
        self.check("*b* /i/ _u_ +s+ =a *b*= ~<c>~ x^{2}",
                   "<strong>b</strong>", "<em>i</em>", "<u>u</u>", "<s>s</s>",
                   "<code>a *b*</code>", "<code>&lt;c&gt;</code>",
                   "<sup>2</sup>")
        text = "a/b/c 2*3*4 snake_case_name $x_{i}$ <b>"
        self.assertEqual(self.check(text), f"<p>{text[:-3]}&lt;b&gt;</p>\n")

    def test_lists(self):
        result = self.check("- [ ] a\n  more\n  - sub\n- [X] b\n\n- c",
                            "task-list-item")
        self.assertEqual(result.count("<input"), 2)
        self.assertEqual(result.count(" checked"), 1)
        self.assertEqual(result.count("<ul>"), 2)
        self.assertNotIn("<p>", result)
        self.check("3. [@3] a\n4. b", '<ol start="3">')
        self.check("- term :: text", "<dt>term</dt>", "<dd>text</dd>")
        self.check("- a\n  * b", "<li>b</li>")
        self.check("- a\n#+begin_src sh\nls\n#+end_src", "</ul>\n<pre>")

    def test_code_is_highlighted_and_escaped(self):
        self.check("#+BEGIN_SRC python :results none\n  if a < b: pass\n"
                   "#+END_SRC", "<span", "&lt;", "language-python")
        self.check("#+begin_example\n,* a\n  - <b>\n#+end_example",
                   "* a\n  - &lt;b&gt;\n")
        self.check(": a\n: b", "a\nb\n</code>")

    def test_blocks(self):
        self.check("#+begin_quote\n- a\n#+end_quote", "<blockquote>", "<li>")
        self.check("#+begin_src python\nnever closed", "never closed")
        self.check("-----", "<hr />")
        self.assertEqual(self.check("# comment\n#+options: toc:nil"), "")

    def test_table(self):
        self.check("| a | b |\n|---+---|\n| <r> | |\n| *1* | |\n#+TBLFM: x",
                   "<th", "<strong>1</strong>", "text-align:right")
        self.assertNotIn("<th", self.check("| a | b |", "<td>a</td>"))

    def test_links(self):
        for link, target in (("file:b.org::*Some Title", "b.org#some-title"),
                             ("file:b c.org::#id", "b%20c.org#id"),
                             ("./b.md", "./b.md"), ("b.org", "b.org"),
                             ("*Some Title", "#some-title"),
                             ("Some Title", "#some-title"), ("#id", "#id"),
                             (r"file:C:\x\y.org", "/mnt/c/x/y.org"),
                             ("file:///C:/x/y.org", "/mnt/c/x/y.org"),
                             ("https://x.org/a?b=1", "https://x.org/a?b=1")):
            self.check(f"[[{link}][la /bel/]]",
                       f'<a href="{target}">la <em>bel</em></a>')
        self.check("see https://x.org/a.", '<a href="https://x.org/a">')
        for link in ("javascript:x", "elisp:x", "id:unknown"):
            self.assertNotIn("href", self.check(f"[[{link}][label]]", "label"))

    def test_images(self):
        self.check("[[file:a b.png]]", '<img src="a%20b.png"')
        self.check("[[x.org][file:a.png]]", '<a href="x.org"><img src="a.png"')

    def test_footnote(self):
        self.check("a[fn:1]\n\n[fn:1] note", 'href="#fn-1"', 'id="fn-1"')

    def test_include_is_not_followed(self):
        self.check(f'#+INCLUDE: "{__file__}"', "<p><code>#+INCLUDE")


class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory()
        cls.disk = Path(cls.temporary.name).resolve()
        cls.root = PurePosixPath(mdview.windows_to_wsl(str(cls.disk)))
        (cls.disk / "sub dir").mkdir()
        (cls.disk / "a & é.md").write_text("# Hello", "utf-8")
        (cls.disk / "evil.md").write_text("<script>alert(1)</script>", "utf-8")
        (cls.disk / "pic.png").write_bytes(b"png")
        (cls.disk / "secret.env").write_text("KEY=1", "utf-8")
        try:
            os.symlink(cls.disk / "secret.env", cls.disk / "link.md")
            cls.has_link = True
        except OSError:  # Windows reserves links to administrators
            cls.has_link = False
        cls.server = mdview.Server(0)
        cls.port = cls.server.server_address[1]
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.temporary.cleanup()

    def get(self, url, host=None):
        connection = http.client.HTTPConnection("127.0.0.1", self.port)
        connection.request("GET", url, headers={
            "Host": host or f"localhost:{self.port}"})
        answer = connection.getresponse()
        body = answer.read().decode("utf-8")
        connection.close()
        return answer, body

    def get_file(self, name):
        return self.get(mdview.path_to_url(self.root / name))

    def test_markdown_file(self):
        answer, body = self.get_file("a & é.md")
        self.assertEqual(answer.status, 200)
        self.assertIn('<h1 id="hello">', body)

    def test_org_file(self):
        (self.disk / "o.org").write_text("* Hello\nsee =a & é.md=", "utf-8")
        answer, body = self.get_file("o.org")
        self.assertEqual(answer.status, 200)
        self.assertIn('<h1 id="hello">', body)
        self.assertIn("%C3%A9.md\"><code>", body)
        self.assertIn("o.org", self.get_file("")[1])

    def test_paths_written_as_code(self):
        (self.disk / ".git").mkdir()
        (self.disk / "top.md").write_text("x", "utf-8")
        (self.disk / "sub dir" / "near.md").write_text("x", "utf-8")
        base = mdview.path_to_url(self.root)
        for code, target in (("near.md", "/sub%20dir/near.md"),
                             ("../top.md", "/top.md"),
                             ("top.md", "/top.md"),
                             ("../top.md#a", "/top.md#a"),
                             ("top.md:12", "/top.md"),
                             (f"{self.disk}/top.md", "/top.md"),
                             ("none.md", None), ("../secret.env", None),
                             ("../near.md", None), ("*.md", None),
                             ("rm top.md", None)):
            result = mdview.render_markdown(f"`{code}`", self.root / "sub dir")
            if target:
                self.assertIn(f'<a href="{base}{target}"><code>', result, code)
            else:
                self.assertNotIn("<a ", result, code)
        result = mdview.render_markdown("[`top.md`](x.md)", self.root)
        self.assertEqual(result.count("<a "), 1)

    def test_image(self):
        answer, _ = self.get_file("pic.png")
        self.assertEqual(answer.getheader("Content-Type"), "image/png")

    def test_folder_lists_only_served_files(self):
        _, body = self.get_file("")
        self.assertIn("sub dir", body)
        self.assertIn("pic.png", body)
        self.assertNotIn("secret.env", body)
        self.assertNotIn("link.md", body)

    def test_refused_and_missing_files(self):
        for name, status in (("secret.env", 403), ("link.md", 403),
                             ("none.md", 404)):
            if name == "link.md" and not self.has_link:
                continue
            answer, body = self.get_file(name)
            self.assertEqual(answer.status, status, name)
            self.assertNotIn("KEY=1", body)

    def test_windows_path_is_redirected(self):
        for url in ("/C:/x/y.md", "/C:%5Cx%5Cy.md"):
            answer, _ = self.get(url)
            self.assertEqual(answer.status, 302)
            self.assertEqual(answer.getheader("Location"), "/mnt/c/x/y.md")

    def test_foreign_host_is_refused(self):
        url = mdview.path_to_url(self.root / "evil.md")
        self.assertEqual(self.get(url, "evil.example")[0].status, 403)

    def test_scripts_of_documents_lack_the_nonce(self):
        answer, body = self.get_file("evil.md")
        policy = answer.getheader("Content-Security-Policy")
        nonce = policy.split("'nonce-")[1].split("'")[0]
        self.assertIn("default-src 'none'", policy)
        self.assertIn("<script>alert(1)</script>", body)
        self.assertEqual(body.count(f'nonce="{nonce}"'), 1)

    def test_version_changes_with_the_file(self):
        path = self.disk / "changing.md"
        path.write_text("a", "utf-8")
        os.utime(path, ns=(10**18, 10**18))
        url = "/.mdview/version?path=" + mdview.path_to_url(
            self.root / "changing.md")
        before = self.get(url)[1]
        os.utime(path, ns=(2 * 10**18, 2 * 10**18))
        self.assertNotEqual(before, self.get(url)[1])


if __name__ == "__main__":
    unittest.main()
