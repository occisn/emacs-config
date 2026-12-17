"""Convert simple Org files to markdown-it tokens.

Going through the tokens which Markdown also produces lets mdview.py handle
both formats alike: heading anchors, task lists, code colours, links.
Only the common Org syntax is known (see README.md, "Org files"); anything
else is shown as plain text. No file is read and no code is run from here.
"""

import html
import re
from urllib.parse import quote

from markdown_it.token import Token

IMAGE = re.compile(r"\.(?:png|jpe?g|gif|svg|webp|bmp|ico|avif)$", re.I)

HEADING = re.compile(r"(\*+)[ \t]+(.*)")
HEADING_TAGS = re.compile(r"(?:^|[ \t]+):([\w@#%:]+):[ \t]*$")
PLANNING = re.compile(r"\s*(?:SCHEDULED|DEADLINE|CLOSED):\s*[<\[]")
DRAWER = re.compile(r"\s*:([\w-]+):\s*$")
PROPERTY = re.compile(r"\s*:([\w-]+)\+?:\s+(.*?)\s*$")
KEYWORD = re.compile(r"\s*#\+([\w-]+)(?:\[.*?\])?:\s*(.*?)\s*$")
BLOCK = re.compile(r"\s*#\+begin_([\w-]+)(?:\s+(.*?))?\s*$", re.I)
COMMENT = re.compile(r"\s*#(?:\s|$)")
FIXED_WIDTH = re.compile(r"\s*:(?:\s(.*))?$")
RULE = re.compile(r"\s*-{5,}\s*$")
TABLE = re.compile(r"\s*\|")
LATEX = re.compile(r"\s*\\begin\{([^}]+)\}")
ITEM = re.compile(r"(\s*)([-+*]|\d+[.)])(?:\s+(.*))?$")
COUNTER = re.compile(r"\[@(\d+)\]\s*")
FOOTNOTE = re.compile(r"\[fn:([\w-]+)\]\s*(.*)")

# Lengths are bounded, or unclosed marks would make long lines very slow
INLINE = re.compile(r"""
    \[\[(?P<target>(?:\\.|[^\[\]\\])+)\](?:\[(?P<label>.{1,1000}?)\])?\]
  | (?P<latex> \\\(.{1,1000}?\\\) | \\\[.{1,1000}?\\\] | \$\$.{1,1000}?\$\$
             | (?<![\w$])\$(?=[^\s$])[^$\n]{1,1000}?(?<=\S)\$(?![\w$]) )
  | <(?P<angle>https?://[^\s<>]+)>
  | (?<!\w)(?P<bare>(?:https?://|file:)[^\s<>\[\]]*[^\s<>\[\].,;:!?'")}*/=~])
  | (?<![^\s\-({'"])(?P<mark>[*/_+=~])(?=\S)
    (?P<marked>[^\n]{1,1000}?(?:\n[^\n]{1,1000}?)?)(?<=\S)(?P=mark)(?![^\s\-.,:;!?'")}\[\\])
  | \[fn:(?P<note>[\w-]+)\]
  | <<(?P<anchor>[^<>\n]+)>>
  | (?<=\S)(?P<script>[\^_])\{(?P<scripted>[^{}\n]+)\}
  | (?P<hard>\\\\[ \t]*(?:\n|$))
  | (?P<soft>\n)
""", re.X | re.S)

EMPHASIS = {"*": ("strong", "strong"), "/": ("em", "em"),
            "_": ("underline", "u"), "+": ("s", "s"),
            "^": ("superscript", "sup")}


# ===== TOKENS =====

def make_open(kind, tag, **attrs):
    token = Token(f"{kind}_open", tag, 1, block=True)
    for name, value in attrs.items():
        token.attrSet(name, value)
    return token


def make_close(kind, tag):
    return Token(f"{kind}_close", tag, -1, block=True)


def make_text(text):
    return Token("text", "", 0, content=text)


def make_html(code):
    return Token("html_inline", "", 0, content=code)


def make_fence(code, lang=""):
    return Token("fence", "code", 0, info=lang, content=code, block=True)


def make_span(kind, text):
    return make_html(f'<span class="org-{kind}">{html.escape(text)}</span>')


def wrap(kind, tag, children):
    return [Token(f"{kind}_open", tag, 1), *children,
            Token(f"{kind}_close", tag, -1)]


def indentation(line):
    return len(line) - len(line.lstrip())


def dedent(lines):
    """Return LINES without their common indentation."""
    margin = min((indentation(x) for x in lines if x.strip()), default=0)
    return [x[margin:] for x in lines]


class Parser:
    """Parser of one document. SLUGIFY gives the anchor of a heading."""

    def __init__(self, slugify):
        self.slugify = slugify
        self.todo = {"TODO"}
        self.done = {"DONE"}
        self.ids = set()

    def parse(self, text):
        # tabs only matter in indentation
        lines = [re.sub(r"^[ \t]+", lambda m: m.group().expandtabs(8), line)
                 for line in text.split("\n")]
        for line in lines:
            keyword = KEYWORD.match(line)
            if keyword and keyword.group(1).lower() in (
                    "todo", "seq_todo", "typ_todo"):
                self.add_todo_keywords(keyword.group(2))
            prop = PROPERTY.match(line)
            if prop and prop.group(1).upper() == "ID":
                self.ids.add(prop.group(2))
        return self.blocks(lines, top=True)

    def add_todo_keywords(self, text):
        words = [re.sub(r"\(.*?\)$", "", w) for w in text.split()]
        split = words.index("|") if "|" in words else len(words) - 1
        self.todo.update(words[:split])
        self.done.update(w for w in words[split:] if w != "|")

    # ----- Inline -----

    def inline(self, text, in_link=False):
        """Return the tokens of TEXT; without links if IN_LINK."""
        result, position = [], 0
        for match in INLINE.finditer(text):
            if match.start() > position:
                result.append(make_text(text[position:match.start()]))
            position = match.end()
            result += self.inline_object(match, in_link)
        if position < len(text):
            result.append(make_text(text[position:]))
        return result

    def inline_object(self, match, in_link):
        found = match.groupdict()
        if found["target"]:
            target = re.sub(r"\\([\[\]\\])", r"\1", found["target"])
            return self.link(target, found["label"], in_link)
        if found["angle"] or found["bare"]:
            return self.link(found["angle"] or found["bare"], None, in_link)
        if found["mark"] in ("=", "~"):
            code = found["marked"].replace("\n", " ")
            return [Token("code_inline", "code", 0, content=code)]
        if found["mark"]:
            return wrap(*EMPHASIS[found["mark"]],
                        self.inline(found["marked"], in_link))
        if found["script"]:
            kind = (EMPHASIS["^"] if found["script"] == "^"
                    else ("subscript", "sub"))
            return wrap(*kind, self.inline(found["scripted"], in_link))
        if found["note"] and not in_link:
            note = found["note"]
            return [make_html(f'<sup><a href="#fn-{note}">{note}</a></sup>')]
        if found["anchor"]:
            anchor = html.escape(self.slugify(found["anchor"]))
            return [make_html(f'<span id="{anchor}"></span>')]
        if found["hard"]:
            return [Token("hardbreak", "br", 0)]
        if found["soft"]:
            return [Token("softbreak", "br", 0)]
        return [make_text(match.group())]

    def link(self, target, label, in_link):
        href = self.link_address(target)
        shown = re.sub(r"^file(?:\+\w+)?:", "", target)
        if href and IMAGE.search(shown) and not label:
            image = Token("image", "img", 0, children=[make_text(shown)],
                          content=shown)
            image.attrs = {"src": href, "alt": ""}
            return [image]
        children = (self.inline(label, in_link=True) if label
                    else [make_text(shown)])
        if in_link or not href:
            return children
        result = wrap("link", "a", children)
        result[0].attrSet("href", href)
        return result

    def link_address(self, target):
        """Return the URL for an Org link TARGET, or None if unsupported."""
        if re.match(r"(?:https?|mailto):", target, re.I):
            return quote(target, safe="/:?#[]@!$&'()*+,;=%~")
        if target.startswith("id:"):
            return "#" + quote(target[3:]) if target[3:] in self.ids else None
        is_file = re.match(r"file(?:\+\w+)?:", target)
        path = target[is_file.end():] if is_file else target
        path, _, search = path.partition("::")
        if not is_file:
            if re.match(r"[A-Za-z][\w+.-]+:", target):
                return None  # elisp:, shell:, attachment:...
            if not (re.match(r"\.{0,2}/|~/|[A-Za-z]:[/\\]", path)
                    or IMAGE.search(path)
                    or re.search(r"\.(?:org|md)$", path, re.I)):
                return self.search_anchor(target, fuzzy=True)
        if path.startswith("~"):
            return None  # home differs between WSL, Windows and Emacs
        if path.startswith("//"):
            path = re.sub(r"^//(?:localhost)?(?=/)", "", path)
        path = path.replace("\\", "/")
        return quote(path, safe="/:") + self.search_anchor(search)

    def search_anchor(self, search, fuzzy=False):
        """Return '#anchor' for the part of a link after '::', or ''."""
        if search.startswith("#"):
            return "#" + quote(search[1:])
        if search.startswith("*") or fuzzy:
            return "#" + quote(self.slugify(search.lstrip("*")))
        return ""

    def inline_token(self, children):
        return Token("inline", "", 0, children=children, block=True)

    def paragraph(self, children):
        return [make_open("paragraph", "p"), self.inline_token(children),
                make_close("paragraph", "p")]

    # ----- Blocks -----

    def blocks(self, lines, top=False):
        """Return the tokens of LINES. Headings only exist at the TOP."""
        result, i = [], 0
        while i < len(lines):
            if not lines[i].strip():
                i += 1
                continue
            tokens, i = self.element(lines, i, top)
            result += tokens
        return result

    def starts_element(self, lines, i, top):
        """Tell whether line I interrupts a paragraph."""
        line = lines[i]
        return bool(
            not line.strip() or (top and HEADING.match(line))
            or any(x.match(line) for x in (
                DRAWER, KEYWORD, COMMENT, FIXED_WIDTH, RULE, TABLE))
            or self.is_item(line, top) or FOOTNOTE.match(line)
            or self.block_end(lines, i, top) or self.latex_end(lines, i))

    def is_item(self, line, top):
        match = ITEM.match(line)
        # '* x' without indentation is a heading
        return match and not (top and match.group(2) == "*"
                              and not match.group(1))

    def find_line(self, lines, start, pattern, top):
        """Return the index of the first match before next heading, or None."""
        for i in range(start, len(lines)):
            if top and HEADING.match(lines[i]):
                return None
            if re.match(pattern, lines[i], re.I):
                return i
        return None

    def block_end(self, lines, i, top):
        match = BLOCK.match(lines[i])
        return match and self.find_line(
            lines, i + 1, rf"\s*#\+end_{re.escape(match.group(1))}\s*$", top)

    def latex_end(self, lines, i):
        match = LATEX.match(lines[i])
        if not match:
            return None
        end = r"\end{" + match.group(1) + "}"
        for j in range(i, len(lines)):
            if end in lines[j]:
                return j
            if not lines[j].strip():
                break
        return None

    def element(self, lines, i, top):
        """Return the tokens of the element at line I, and the next index."""
        line = lines[i]
        if top and HEADING.match(line):
            return self.heading(lines, i)
        end = self.block_end(lines, i, top)
        if end:
            return self.block(lines[i], lines[i + 1:end], top), end + 1
        end = self.latex_end(lines, i)
        if end is not None:
            return [make_fence("\n".join(lines[i:end + 1]) + "\n",
                               "latex")], end + 1
        match = DRAWER.match(line)
        if match:
            name = match.group(1).upper()
            end = self.find_line(lines, i + 1, r"\s*:end:\s*$", top)
            if end and name in ("PROPERTIES", "LOGBOOK"):
                return [], end + 1
            if end or name == "END":
                return [], i + 1  # other drawers: show their content
        match = KEYWORD.match(line)
        if match:
            return self.keyword(line, *match.groups()), i + 1
        if COMMENT.match(line):
            return [], i + 1
        if RULE.match(line):
            return [Token("hr", "hr", 0, block=True)], i + 1
        if FIXED_WIDTH.match(line):
            start = i
            while i < len(lines) and FIXED_WIDTH.match(lines[i]):
                i += 1
            code = [FIXED_WIDTH.match(x).group(1) or ""
                    for x in lines[start:i]]
            return [make_fence("\n".join(code) + "\n")], i
        if TABLE.match(line):
            start = i
            while i < len(lines) and TABLE.match(lines[i]):
                i += 1
            return self.table(lines[start:i]), i
        if self.is_item(line, top):
            return self.list(lines, i, top)
        start = i
        i += 1
        while i < len(lines) and not self.starts_element(lines, i, top):
            i += 1
        text = "\n".join(x.strip() for x in lines[start:i])
        note = FOOTNOTE.match(line)
        if note:
            name = note.group(1)
            children = self.inline(text[note.start(2):])
            children.insert(0, make_html(
                f'<sup id="fn-{name}">{name}</sup> '))
        else:
            children = self.inline(text)
        return self.paragraph(children), i

    def heading(self, lines, i):
        stars, title = HEADING.match(lines[i]).groups()
        i += 1
        before, after, following = [], [], []
        tags = HEADING_TAGS.search(title)
        if tags:
            title = title[:tags.start()]
            after = [make_text(" "),
                     make_span("tag", tags.group(1).replace(":", " "))]
        word = title.split(" ", 1)[0]
        if word in self.todo | self.done:
            before = [make_span("todo" if word in self.todo else "done", word),
                      make_html(" ")]
            title = title[len(word):].lstrip()
        priority = re.match(r"\[#(\w+)\]\s*", title)
        if priority:
            before += [make_span("tag", priority.group(1)), make_html(" ")]
            title = title[priority.end():]
        if after:  # not part of the anchor
            after[0] = make_html(" ")
        if i < len(lines) and PLANNING.match(lines[i]):
            following = self.paragraph([make_span("date", lines[i].strip())])
            i += 1
        if i < len(lines) and re.match(r"\s*:properties:\s*$", lines[i], re.I):
            end = self.find_line(lines, i + 1, r"\s*:end:\s*$", True)
            for line in lines[i + 1:end] if end else []:
                prop = PROPERTY.match(line)
                if prop and prop.group(1).upper() in ("CUSTOM_ID", "ID"):
                    anchor = html.escape(prop.group(2))
                    before.insert(0, make_html(f'<span id="{anchor}"></span>'))
            i = end + 1 if end else i
        tag = f"h{min(len(stars), 6)}"
        children = before + self.inline(title.strip()) + after
        return [make_open("heading", tag), self.inline_token(children),
                make_close("heading", tag), *following], i

    def keyword(self, line, name, value):
        name = name.lower()
        if not value:
            return []
        if name == "title":
            return [make_open("heading", "h1"),
                    self.inline_token(self.inline(value)),
                    make_close("heading", "h1")]
        if name in ("subtitle", "author", "date", "caption"):
            return self.paragraph(wrap("em", "em", self.inline(value)))
        if name == "include":  # not followed: it could name any file
            return self.paragraph(
                [Token("code_inline", "code", 0, content=line.strip())])
        return []

    def block(self, first, lines, top):
        name, arguments = BLOCK.match(first).groups()
        name, words = name.lower(), (arguments or "").split()
        if name == "comment":
            return []
        if name in ("src", "example", "export"):
            code = "\n".join(re.sub(r"^(\s*),(,*(?:\*|#\+))", r"\1\2", x)
                             for x in dedent(lines))
            code += "\n" if code else ""
            lang = words[0] if words and words[0][0] not in ":-" else ""
            if name == "export" and lang.lower() == "html":
                return [Token("html_block", "", 0, content=code, block=True)]
            return [make_fence(code, "" if name == "example" else lang)]
        if name == "verse":
            children = []
            for line in dedent(lines):
                blanks = "\u00a0" * indentation(line)
                children += [make_text(blanks), *self.inline(line.strip()),
                             Token("hardbreak", "br", 0)]
            return self.paragraph(children[:-1])
        content = self.blocks(lines, top)
        if name == "quote":
            return [make_open("blockquote", "blockquote"), *content,
                    make_close("blockquote", "blockquote")]
        style = {"style": "text-align: center"} if name == "center" else {}
        return [make_open("div", "div", **style), *content,
                make_close("div", "div")]

    def table(self, lines):
        groups, aligns = [[]], {}
        for line in lines:
            line = line.strip()
            if line.startswith("|-"):
                groups.append([])
                continue
            cells = [x.strip() for x in line.strip("|").split("|")]
            if all(re.fullmatch(r"(?:<[lrc]?\d*>)?", x) for x in cells) \
                    and any(cells):
                for column, cell in enumerate(cells):
                    side = re.match(r"<([lrc])", cell)
                    if side:
                        aligns[column] = {"l": "left", "r": "right",
                                          "c": "center"}[side.group(1)]
                continue
            groups[-1].append(cells)
        groups = [g for g in groups if g]
        head = groups.pop(0) if len(groups) > 1 else []
        result = [make_open("table", "table")]
        for kind, tag, rows in (
                ("thead", "th", head),
                ("tbody", "td", [row for g in groups for row in g])):
            if not rows:
                continue
            result.append(make_open(kind, kind))
            for row in rows:
                result.append(make_open("tr", "tr"))
                for column, cell in enumerate(row):
                    style = ({"style": f"text-align:{aligns[column]}"}
                             if column in aligns else {})
                    cell = cell.replace(r"\vert", "|")
                    result += [make_open(tag, tag, **style),
                               self.inline_token(self.inline(cell)),
                               make_close(tag, tag)]
                result.append(make_close("tr", "tr"))
            result.append(make_close(kind, kind))
        return result + [make_close("table", "table")]

    def list(self, lines, i, top):
        margin = indentation(lines[i])
        marker, first = ITEM.match(lines[i]).group(2, 3)
        if marker[0].isdigit():
            kind, tag = "ordered_list", "ol"
        elif re.search(r"(?:^|\s)::(?:\s|$)", first or ""):
            kind, tag = "dl", "dl"
        else:
            kind, tag = "bullet_list", "ul"
        result = [make_open(kind, tag)]
        while (i < len(lines) and indentation(lines[i]) == margin
               and self.is_item(lines[i], top)):
            text = ITEM.match(lines[i]).group(3) or ""
            body, i = self.item_body(lines, i + 1, margin, top)
            counter = COUNTER.match(text)
            if counter:
                text = text[counter.end():]
                if tag == "ol" and len(result) == 1:
                    result[0].attrSet("start", counter.group(1))
            term = None
            if tag == "dl":
                parts = re.split(r"(?:^|\s+)::(?:\s+|$)", text, maxsplit=1)
                if len(parts) == 2:
                    term, text = parts
            content = self.blocks([text, *dedent(body)])
            self.hide_paragraph(content)
            if tag == "dl":
                if term is not None:
                    result += [make_open("dt", "dt"),
                               self.inline_token(self.inline(term)),
                               make_close("dt", "dt")]
                result += [make_open("dd", "dd"), *content,
                           make_close("dd", "dd")]
            else:
                result += [make_open("list_item", "li"), *content,
                           make_close("list_item", "li")]
            # one blank line may separate items
            if (i + 1 < len(lines) and not lines[i].strip()
                    and indentation(lines[i + 1]) == margin
                    and self.is_item(lines[i + 1], top)):
                i += 1
        return result + [make_close(kind, tag)], i

    def hide_paragraph(self, content):
        """Remove the <p> of an item which starts with its only paragraph."""
        depth = paragraphs = 0
        for token in content:
            paragraphs += token.type == "paragraph_open" and depth == 0
            depth += token.nesting
        if paragraphs == 1 and content[0].type == "paragraph_open":
            content[0].hidden = content[2].hidden = True

    def item_body(self, lines, i, margin, top):
        """Return the lines of an item after its first, and the next index."""
        start = end = i
        while i < len(lines):
            if not lines[i].strip():
                if i + 1 < len(lines) and not lines[i + 1].strip():
                    break  # two blank lines end a list
                i += 1
                continue
            if indentation(lines[i]) <= margin:
                break
            # the content of a block may be less indented than the item
            i = (self.block_end(lines, i, top) or i) + 1
            end = i
        return lines[start:end], end


def parse(text, slugify):
    """Return the markdown-it tokens of Org TEXT."""
    return Parser(slugify).parse(text)
