#!/usr/bin/env python3
"""mdview: read local Markdown and Org files in the browser, like on GitHub.

One small web server, bound to 127.0.0.1, renders any .md or .org file designated
by its full path: http://localhost:8765/full/path/to/file.md
See README.md for usage and for the security model.
"""

import argparse
import functools
import html
import http.client
import json
import os
import posixpath
import re
import secrets
import signal
import subprocess
import sys
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path, PurePosixPath
from urllib.parse import parse_qs, quote, unquote, urlsplit

from markdown_it import MarkdownIt
from markdown_it.token import Token
from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import get_lexer_by_name
from pygments.util import ClassNotFound

import orgmode

DEFAULT_PORT = 8765
HERE = Path(__file__).resolve().parent
LOG_FILE = Path.home() / ".cache" / "mdview.log"

MARKDOWN_SUFFIXES = {".md", ".markdown"}
ORG_SUFFIXES = {".org"}
DOCUMENT_SUFFIXES = MARKDOWN_SUFFIXES | ORG_SUFFIXES
IMAGE_TYPES = {
    ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg",
    ".gif": "image/gif", ".svg": "image/svg+xml", ".webp": "image/webp",
    ".bmp": "image/bmp", ".ico": "image/x-icon", ".avif": "image/avif",
}


# ===== PATHS =====

# Files are designated by their WSL path (/mnt/c/..., /home/...) everywhere,
# as a PurePosixPath; `on_disk` gives the path to use for actual file access.

WINDOWS_PATH = re.compile(r"^/?([A-Za-z]):(?:[/\\]|$)")
WSL_SHARE = re.compile(r"^[/\\]{2}wsl(?:\.localhost|\$)[/\\][^/\\]+", re.I)


def windows_to_wsl(path):
    """Turn 'C:/foo', 'C:\\foo' or '/C:/foo' into '/mnt/c/foo'.

    Likewise, turn '//wsl.localhost/Ubuntu/home' into '/home'.
    Any other path is returned unchanged."""
    share = WSL_SHARE.match(path)
    if share:
        return path[share.end():].replace("\\", "/") or "/"
    match = WINDOWS_PATH.match(path)
    if not match:
        return path
    rest = path[match.end():].replace("\\", "/")
    return f"/mnt/{match.group(1).lower()}/{rest}"


@functools.lru_cache(maxsize=None)
def default_distribution():
    """Return the name of the default WSL distribution (Windows only)."""
    import winreg
    root = r"Software\Microsoft\Windows\CurrentVersion\Lxss"
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, root) as key:
        identifier = winreg.QueryValueEx(key, "DefaultDistribution")[0]
        with winreg.OpenKey(key, identifier) as distribution:
            return winreg.QueryValueEx(distribution, "DistributionName")[0]


def on_disk(path):
    """Return the Path through which this system accesses WSL path PATH."""
    if os.name != "nt":
        return Path(path)
    drive = re.match(r"^/mnt/([a-z])(?:/|$)", str(path))
    if drive:
        return Path(f"{drive.group(1)}:/{str(path)[drive.end():]}")
    return Path(f"//wsl.localhost/{default_distribution()}{path}")


def path_to_url(path):
    """Return the URL path (percent-encoded) under which PATH is served."""
    return quote(str(path), safe="/")


def is_served_file(path):
    """Tell whether PATH has a type we accept to serve.

    Symbolic links are resolved first, so that 'notes.md -> .env' is refused."""
    suffixes = DOCUMENT_SUFFIXES | IMAGE_TYPES.keys()
    return (path.suffix.lower() in suffixes
            and on_disk(path).resolve().suffix.lower() in suffixes)


# ===== MARKDOWN =====

def highlight_code(code, lang, _attrs):
    """Return CODE as highlighted HTML, or '' to let markdown-it escape it."""
    if not lang:
        return ""
    try:
        lexer = get_lexer_by_name(lang, stripnl=False)
    except ClassNotFound:
        return ""
    return highlight(code, lexer, HtmlFormatter(nowrap=True))


def rewrite_link(url):
    """Make absolute local links (C:/..., file:///...) point to this server."""
    if url.lower().startswith("file://"):
        url = re.sub(r"(?i)^file://(localhost)?", "", url)
    plain = url.replace("%5C", "/").replace("\\", "/")
    if WINDOWS_PATH.match(plain):
        return windows_to_wsl(plain)
    return url


def make_parser():
    md = MarkdownIt("commonmark", {"html": True, "highlight": highlight_code})
    md.enable(["table", "strikethrough"])
    try:
        import linkify_it  # noqa: F401  (optional: bare URLs become links)
        md.options["linkify"] = True
        md.enable("linkify")
        # '.md' is a top-level domain: without this, the words 'README.md'
        # would become links to http://README.md
        md.linkify.set({"fuzzy_link": False, "fuzzy_email": False})
    except ImportError:
        pass
    default_validate = md.validateLink
    md.validateLink = lambda url: (
        url.lower().startswith("file://") or default_validate(url))
    return md


def slugify(text):
    """Return the anchor GitHub gives to a heading."""
    text = re.sub(r"[^\w\- ]", "", text.strip().lower())
    return text.replace(" ", "-")


def plain_text(inline):
    return "".join(t.content for t in inline.children or []
                   if t.type in ("text", "code_inline"))


def add_heading_anchors(tokens):
    seen = {}
    for i, token in enumerate(tokens):
        if token.type != "heading_open":
            continue
        slug = slugify(plain_text(tokens[i + 1]))
        count = seen.get(slug, 0)
        seen[slug] = count + 1
        token.attrSet("id", f"{slug}-{count}" if count else slug)


def add_task_lists(tokens):
    for i in range(2, len(tokens)):
        if not (tokens[i].type == "inline"
                and tokens[i - 1].type == "paragraph_open"
                and tokens[i - 2].type == "list_item_open"):
            continue
        children = tokens[i].children
        match = children and re.match(r"\[([ xX])\]\s", children[0].content)
        if children and children[0].type == "text" and match:
            children[0].content = children[0].content[match.end():]
            box = Token("html_inline", "", 0)
            checked = "" if match.group(1) == " " else " checked"
            box.content = ('<input type="checkbox" disabled'
                           f' class="task-list-item-checkbox"{checked}> ')
            children.insert(0, box)
            tokens[i - 2].attrJoin("class", "task-list-item")


def add_alerts(tokens):
    """Render '> [!NOTE]' and its siblings as GitHub alerts."""
    for i in range(len(tokens) - 2):
        if not (tokens[i].type == "blockquote_open"
                and tokens[i + 2].type == "inline"):
            continue
        children = tokens[i + 2].children
        first = children[0].content if children else ""
        match = re.fullmatch(
            r"\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*", first, re.I)
        if not match:
            continue
        kind = match.group(1).lower()
        # drop the marker and the line break after it
        del children[:2]
        title = Token("html_inline", "", 0)
        title.content = ('<span class="markdown-alert-title">'
                         f"{kind.capitalize()}</span>")
        children.insert(0, title)
        level = tokens[i].level
        tokens[i].tag = "div"
        tokens[i].attrSet("class", f"markdown-alert markdown-alert-{kind}")
        for token in tokens[i + 1:]:
            if token.type == "blockquote_close" and token.level == level:
                token.tag = "div"
                break


def rewrite_links(tokens):
    for token in tokens:
        for child in token.children or []:
            for name in ("href", "src"):
                if child.attrs.get(name):
                    child.attrs[name] = rewrite_link(child.attrs[name])


# path, then optional '#anchor' or ':line'
CODE_PATH = re.compile(r"([^<>*?|\"\x00-\x1f#]+?\.\w+)(#[^\s#]+|:\d+(?:[-:]\d+)?)?")


def find_file(name, folder):
    """Return the existing served file which NAME designates, or None.

    A relative NAME is searched in FOLDER, then in each parent folder up to
    the root of the git repository, since documents often name files that way."""
    name = windows_to_wsl(name)
    bases = [folder]
    if not name.startswith(("/", "./", "../")):
        for base in [folder, *folder.parents]:
            if on_disk(base / ".git").exists():
                bases += folder.parents[:len(folder.parts) - len(base.parts)]
                break
    for base in bases:
        path = PurePosixPath(posixpath.normpath(base / name))
        if is_served_file(path) and on_disk(path).is_file():
            return path
    return None


def link_code_paths(tokens, folder):
    """Make `path/to/file.md`, written as code, a link if the file exists."""
    for token in tokens:
        children, in_link = [], False
        for child in token.children or []:
            if child.type in ("link_open", "link_close"):
                in_link = child.type == "link_open"
            match = (child.type == "code_inline" and not in_link
                     and CODE_PATH.fullmatch(child.content.strip()))
            path = match and find_file(match.group(1), folder)
            if path:
                suffix = match.group(2) or ""
                anchor = quote(suffix, safe="#%") if suffix[:1] == "#" else ""
                link = Token("link_open", "a", 1)
                link.attrSet("href", path_to_url(path) + anchor)
                children += [link, child, Token("link_close", "a", -1)]
            else:
                children.append(child)
        if token.children:
            token.children = children


FRONT_MATTER = re.compile(r"\A---[ \t]*\n(.*?\n)---[ \t]*(?:\n|\Z)", re.S)


def render_markdown(text, folder=None):
    """Return the HTML of Markdown TEXT, from a file located in FOLDER."""
    text = text.replace("\r\n", "\n")
    front = ""
    match = FRONT_MATTER.match(text)
    if match and re.search(r"^[\w-]+:", match.group(1), re.M):
        front = f"```yaml\n{match.group(1)}```\n\n"
        text = text[match.end():]
    md = make_parser()
    return render_tokens(md, md.parse(front + text), folder)


def render_org(text, folder=None):
    """Return the HTML of Org TEXT, from a file located in FOLDER."""
    tokens = orgmode.parse(text.replace("\r\n", "\n"), slugify)
    return render_tokens(make_parser(), tokens, folder)


def render_tokens(md, tokens, folder):
    """Return the HTML of TOKENS, with the features common to all formats."""
    add_heading_anchors(tokens)
    add_task_lists(tokens)
    add_alerts(tokens)
    rewrite_links(tokens)
    if folder:
        link_code_paths(tokens, folder)
    return md.renderer.render(tokens, md.options, {})


# ===== PAGES =====

PAGE_CSS = """
:root { color-scheme: light dark; }
body { margin: 0; background: #ffffff; }
.breadcrumb { font: 13px/1.5 -apple-system, "Segoe UI", sans-serif;
  padding: 8px 24px; border-bottom: 1px solid #d1d9e0; color: #59636e;
  overflow-wrap: anywhere; }
.breadcrumb a { color: #0969da; text-decoration: none; }
.breadcrumb a:hover { text-decoration: underline; }
.markdown-body { box-sizing: border-box; max-width: 980px; margin: 0 auto;
  padding: 32px 24px 64px; }
.markdown-body .task-list-item { list-style: none; }
.markdown-body .task-list-item > input,
.markdown-body .task-list-item > p > input { margin: 0 .2em .25em -1.4em; }
.org-todo { color: #d1242f; }
.org-done { color: #1a7f37; }
.org-tag, .org-date { font-size: 85%; font-weight: normal; color: #59636e; }
.markdown-body .markdown-alert-title { display: block; margin-bottom: 8px; }
@media (prefers-color-scheme: dark) {
  body { background: #0d1117; }
  .breadcrumb { border-color: #3d444d; color: #9198a1; }
  .breadcrumb a { color: #4493f8; }
  .org-todo { color: #f85149; }
  .org-done { color: #3fb950; }
  .org-tag, .org-date { color: #9198a1; }
}
"""


def stylesheet():
    """Return GitHub's stylesheet, code colours and page layout."""
    scope = ".markdown-body pre code"

    def colours(style):
        rules = HtmlFormatter(style=style).get_style_defs(scope).splitlines()
        # keep token colours only: GitHub's stylesheet sets the background
        return "\n".join(r for r in rules if r.startswith(scope + " ."))

    github = (HERE / "static" / "github-markdown.css").read_text("utf-8")
    return "\n".join([
        github, colours("default"),
        "@media (prefers-color-scheme: dark) {", colours("github-dark"), "}",
        PAGE_CSS])


# Reloads the page when the file changes. Polling rather than a permanent
# connection: browsers allow only six of those per server, hence six tabs.
RELOAD_JS = """
const url = "/.mdview/version?path=" + encodeURIComponent(%s);
const initial = %s;
setInterval(async () => {
  if (document.hidden) return;
  try {
    const answer = await fetch(url);
    if (answer.ok && await answer.text() !== initial) location.reload();
  } catch (e) { /* server stopped: keep the page as it is */ }
}, 1000);
"""


def js_string(text):
    """Return TEXT as a JavaScript literal which is safe inside <script>."""
    return json.dumps(text).replace("<", "\\u003c")


def breadcrumb(path):
    links = ['<a href="/">/</a>']
    for parent in [*reversed(path.parents), path][1:]:
        links.append(f'<a href="{path_to_url(parent)}">'
                     f"{html.escape(parent.name)}</a>")
    return links[0] + " " + " / ".join(links[1:])


def make_page(title, path, body, nonce, version=None):
    script = ""
    if version is not None:
        code = RELOAD_JS % (js_string(str(path)), js_string(version))
        script = f'<script nonce="{nonce}">{code}</script>'
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<link rel="stylesheet" href="/.mdview/style.css">
{script}
</head>
<body>
<nav class="breadcrumb">{breadcrumb(path)}</nav>
<article class="markdown-body">
{body}
</article>
</body>
</html>
"""


def render_directory(path):
    """Return the HTML listing subfolders, documents and images of PATH."""
    folders, files = [], []
    with os.scandir(on_disk(path)) as entries:
        for entry in entries:
            try:
                if entry.is_dir():
                    folders.append(entry.name)
                elif is_served_file(path / entry.name):
                    files.append(entry.name)
            except OSError:
                continue  # broken link, or protected Windows system file
    rows = []
    for names, icon in ((folders, "📁"), (files, "📄")):
        for name in sorted(names, key=str.casefold):
            rows.append(f'<li>{icon} <a href="{path_to_url(path / name)}">'
                        f"{html.escape(name)}</a></li>")
    listing = "\n".join(rows) or "<li>No folder, document or image.</li>"
    return (f"<h2>{html.escape(path.name or '/')}</h2>\n"
            f'<ul style="list-style: none; padding-left: 0">{listing}</ul>')


def file_version(path):
    return str(on_disk(path).stat().st_mtime_ns)


def code_version():
    """Identify the current source code, to replace outdated servers."""
    return " ".join(str((HERE / name).stat().st_mtime_ns)
                    for name in ("mdview.py", "orgmode.py"))


# ===== SERVER =====

class Handler(BaseHTTPRequestHandler):
    server_version = "mdview"
    sys_version = ""

    def log_message(self, *_args):
        pass  # no trace of which files are read

    def reply(self, status, content_type, body, nonce=None, headers=()):
        if isinstance(body, str):
            body = body.encode("utf-8")
        # Documents may contain raw HTML: only our own script, which carries
        # the nonce, may run.
        script = f"script-src 'nonce-{nonce}'; " if nonce else ""
        policy = ("default-src 'none'; img-src 'self' http: https: data:; "
                  "style-src 'self' 'unsafe-inline'; connect-src 'self'; "
                  f"{script}base-uri 'none'; form-action 'none'; "
                  "frame-ancestors 'none'")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Content-Security-Policy", policy)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Referrer-Policy", "same-origin")
        self.send_header("Cache-Control", "no-store")
        for name, value in headers:
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def reply_page(self, status, title, path, body, version=None):
        nonce = secrets.token_urlsafe(16)
        self.reply(status, "text/html; charset=utf-8",
                   make_page(title, path, body, nonce, version), nonce)

    def reply_error(self, status, path, message):
        self.reply_page(status, message, path,
                        f"<h2>{html.escape(message)}</h2>"
                        f"<p><code>{html.escape(str(path))}</code></p>")

    def host_is_local(self):
        """Refuse foreign Host headers, as used by DNS rebinding attacks."""
        port = self.server.server_address[1]
        return self.headers.get("Host") in (f"localhost:{port}",
                                            f"127.0.0.1:{port}")

    def do_GET(self):
        try:
            if not self.host_is_local():
                self.reply(403, "text/plain", "Forbidden host")
                return
            parts = urlsplit("http://localhost" + self.path)
            if parts.path.startswith("/.mdview/"):
                self.serve_internal(parts)
            else:
                self.serve_path(unquote(parts.path))
        except (BrokenPipeError, ConnectionResetError):
            pass  # the browser closed the tab

    do_HEAD = do_GET

    def serve_internal(self, parts):
        if parts.path == "/.mdview/ping":
            self.reply(200, "application/json", json.dumps(
                {"app": "mdview", "pid": os.getpid(),
                 "code": self.server.code_version}))
        elif parts.path == "/.mdview/style.css":
            self.reply(200, "text/css; charset=utf-8", self.server.css)
        elif parts.path == "/.mdview/version":
            path = PurePosixPath(parse_qs(parts.query).get("path", [""])[0])
            try:
                if not (path.is_absolute() and is_served_file(path)):
                    raise FileNotFoundError
                self.reply(200, "text/plain", file_version(path))
            except (OSError, ValueError):
                self.reply(404, "text/plain", "Not found")
        else:
            self.reply(404, "text/plain", "Not found")

    def serve_path(self, raw):
        wsl = windows_to_wsl(raw)
        # normpath keeps a double leading slash, hence the lstrip
        path = PurePosixPath(posixpath.normpath("/" + wsl.lstrip("/")))
        if wsl != raw:
            self.reply(302, "text/plain", "",
                       headers=[("Location", path_to_url(path))])
            return
        try:
            if on_disk(path).is_dir():
                self.reply_page(200, path.name or "/", path,
                                render_directory(path))
            elif not is_served_file(path):
                self.reply_error(
                    403, path, "Only Markdown files, Org files and images are served")
            elif not on_disk(path).is_file():
                self.reply_error(404, path, "File not found")
            elif path.suffix.lower() in DOCUMENT_SUFFIXES:
                # version first: a change while reading then triggers a reload
                version = file_version(path)
                text = on_disk(path).read_text("utf-8-sig", errors="replace")
                render = (render_org if path.suffix.lower() in ORG_SUFFIXES
                          else render_markdown)
                self.reply_page(200, path.name, path,
                                render(text, path.parent), version)
            else:
                self.reply(200, IMAGE_TYPES[path.suffix.lower()],
                           on_disk(path).read_bytes())
        except PermissionError:
            self.reply_error(403, path, "Permission denied")
        except (OSError, ValueError, RuntimeError):
            self.reply(404, "text/plain", "Not found")


class Server(ThreadingHTTPServer):
    daemon_threads = True
    # On Windows, this option would let two servers share the port
    allow_reuse_address = os.name != "nt"

    def __init__(self, port):
        super().__init__(("127.0.0.1", port), Handler)
        self.css = stylesheet()
        self.code_version = code_version()


# ===== COMMAND LINE =====

def ping(port):
    """Return the running mdview server's details, or None."""
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
    try:
        connection.request("GET", "/.mdview/ping")
        answer = json.loads(connection.getresponse().read())
        return answer if answer.get("app") == "mdview" else None
    except (OSError, ValueError, AttributeError, http.client.HTTPException):
        return None
    finally:
        connection.close()


def wait_until(condition, seconds=10):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if condition():
            return True
        time.sleep(0.05)
    return False


def stop_server(port):
    """Stop the server, if any. Return whether one was running."""
    running = ping(port)
    if not running:
        return False
    os.kill(running["pid"], signal.SIGTERM)
    wait_until(lambda: ping(port) is None)
    return True


def ensure_server(port):
    """Start the server in the background unless it already runs.

    A server started from older source code is replaced."""
    running = ping(port)
    if running:
        if running["code"] == code_version():
            return
        stop_server(port)
    LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
    if os.name == "nt":
        detached = {"creationflags": subprocess.CREATE_NO_WINDOW
                    | subprocess.CREATE_NEW_PROCESS_GROUP}
    else:
        detached = {"start_new_session": True}
    with open(LOG_FILE, "w", encoding="utf-8") as log:
        subprocess.Popen(
            [sys.executable, str(Path(__file__).resolve()),
             "--serve", "--port", str(port)],
            stdin=subprocess.DEVNULL, stdout=log, stderr=log,
            cwd=Path.home(), **detached)
    if not wait_until(lambda: ping(port)):
        sys.exit(f"mdview: the server did not start, see {LOG_FILE}")


def main():
    parser = argparse.ArgumentParser(
        prog="mdview", description="Read Markdown and Org files in the browser.")
    parser.add_argument("paths", nargs="*", metavar="PATH",
                        help="file or folder, as a WSL or Windows path "
                             "(default: current folder)")
    parser.add_argument("-n", "--no-open", action="store_true",
                        help="print the URL without opening the browser")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--serve", action="store_true",
                        help="run the server in the foreground")
    parser.add_argument("--stop", action="store_true",
                        help="stop the background server")
    args = parser.parse_args()

    if args.serve:
        try:
            Server(args.port).serve_forever()
        except KeyboardInterrupt:
            pass
        return
    if args.stop:
        print("mdview: stopped" if stop_server(args.port)
              else "mdview: not running")
        return

    targets = []
    for name in args.paths or ["."]:
        path = windows_to_wsl(name)
        if not path.startswith("/"):
            path = windows_to_wsl(os.path.abspath(path))
        path = PurePosixPath(posixpath.normpath(path))
        if not on_disk(path).exists():
            sys.exit(f"mdview: no such file or folder: {path}")
        if not on_disk(path).is_dir() and not is_served_file(path):
            sys.exit(f"mdview: not a Markdown file, an Org file or an image: {path}")
        targets.append(path)
    ensure_server(args.port)
    for path in targets:
        url = f"http://localhost:{args.port}{path_to_url(path)}"
        print(url)
        if not args.no_open:
            webbrowser.open(url)


if __name__ == "__main__":
    main()
