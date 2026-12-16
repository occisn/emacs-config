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
