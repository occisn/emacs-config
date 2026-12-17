# mdview

Read local Markdown and Org files in the browser, rendered like GitHub: tables,
code highlighting, task lists, alerts, light and dark themes. Links between files
can be followed, and a page reloads by itself when its file changes.

## Usage

```bash
mdview notes.md              # open a file
mdview a.md ../b/c.org       # several files, one tab each
mdview                       # browse the current folder
mdview 'C:\Users\x\notes.md' # Windows paths work too
mdview -n notes.md           # print the URL, do not open the browser
mdview --stop                # stop the background server
```

The server starts when first needed and is shared by all tabs. Once it runs,
any full path can be typed in the browser:

```
http://localhost:8765/mnt/c/Users/x/notes.md
http://localhost:8765/C:/Users/x/notes.md
```

In Emacs: `M-x my/markdown-preview-in-browser`, or (`C-c d`) `v` in the Markdown
hydra and `p` in the Org hydra. In dired, the command opens the file at point.

## Org files

`orgmode.py` converts simple Org files directly, without pandoc or Emacs.

- Supported: headings (TODO keywords, priority, tags, planning line), emphasis,
  lists, checkboxes, tables, links, images, footnotes, `src`, `example`,
  `quote`, `verse`, `center` and HTML `export` blocks.
- Links can lead to `file:x.org::*Heading`, `::#custom-id`, or a heading of the
  same file.
- Hidden: comments, `PROPERTIES` and `LOGBOOK` drawers, and settings such as
  `#+OPTIONS`.
- Not supported: `#+INCLUDE` (never followed), macros, entities such as
  `\alpha`, column formulas, `~/` links, and `id:` links to other files. TODO
  keywords other than `TODO` and `DONE` must be declared in the file with
  `#+TODO:`.

## Installation

Once per machine, from WSL; requires Python 3 on Windows:

```bash
bash install.sh
```

It creates a private environment in `%LOCALAPPDATA%\mdview\venv` and the
`mdview` command in `~/.local/bin`.

## Design

- A path written as code, such as `` `../notes.md` ``, becomes a link if the file
  exists. GitHub does not do this. A relative path is searched from the
  document's folder, then from its parents up to the root of the git repository.
- `mdview.py` is both the server and the command line; `orgmode.py` turns Org
  text into the same tokens as the Markdown parser, so that both formats share
  anchors, task lists, code colours and links; `mdview.sh` is the WSL
  launcher.
- **The server runs on Windows Python**, not in WSL: with mirrored networking,
  Windows could not connect to a server bound to 127.0.0.1 in WSL (observed on
  2026-12-16). WSL files are read through `\\wsl.localhost`, using the default
  distribution.
- Open tabs check their file every second, only while visible.
- After `mdview.py` or `orgmode.py` is modified, the next `mdview` call restarts the server.

## Security

- Listens on 127.0.0.1 only, and refuses requests for another host name (DNS
  rebinding).
- Serves only Markdown files, Org files, images and folder listings, after resolving
  symbolic links.
- Viewing an Org file runs no code and reads no other file's content.
- JavaScript inside documents is blocked by a Content-Security-Policy.
- Nothing is sent out, except that images hosted on the web are loaded from
  there.

## Limits

- Mermaid diagrams and mathematics are shown as source.
- Links to other file types (`.py`, `.pdf`...) are refused.
- Symbolic links inside the WSL file system are not followed.

## Tests

```bash
python3 -m unittest discover tests
"$(cat ~/.config/mdview-python)" -m unittest discover tests   # on Windows
```

## Credits

`static/github-markdown.css` comes from
[github-markdown-css](https://github.com/sindresorhus/github-markdown-css)
(MIT, see [its license](static/LICENSE-github-markdown-css)).
