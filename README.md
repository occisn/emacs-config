# emacs-config

Blog entry (a bit outdated): [https://www.effectivelambda.org/en/blog/003-my-emacs-config.html](https://www.effectivelambda.org/en/blog/003-my-emacs-config.html)

This is my _actual_ **init.el** file and initialization files, on **Windows** and **Linux** (including WSL).

I use the _same_ configuration files (stored on cloud) on my different computers.

I make no claim whatsoever that it could serve as a reference. It’s simply the result of several years of personal configuration of Emacs to my needs. Emacs is my everyday main work tool.

It’s probably not forkable as is, since it relies on _(i)_ a few external executables and _(ii)_ personal paths. See the `Paths to directories and files` section in the code.

Some comments in the code have probably become outdated over time.

## What I like about my configuration

**(1)** Integration with [Claude Code](https://claude.com/claude-code), on Windows (where it runs in WSL) and within WSL:
- `F2` opens Claude in an Emacs buffer from anywhere, in a sandbox directory (or in Downloads with `C-u`);
- the shells hydra (`C-c g` then `S`) launches it in the directory of the current buffer, either in an Emacs buffer (`k`) or in a Windows Terminal tab (`l`), with an optional session name for which each repository can propose a default;
- sessions start with Remote Control enabled, so that they can be followed from the web or a phone;
- inside Emacs, the terminal is [ghostel](https://github.com/dakra/ghostel), with fallback fonts for the symbols used by Claude Code;
- and the word "ultrathink" is displayed in rainbow colors in org-mode, as in Claude Code.

**(2)** I’ve tried to create a mode-specific hydra for each mode I use regularly, which can always be triggered _with the same keystroke_ (`C-c d`). See `mode-dependent hydra launcher` in the code.

**(3)** Based on a tailored function, `C-c c` kills (copies to clipboard) the most relevant current text: word, inline code, org-mode or Markdown block, etc. depending on the context.

**(4)** Fine-tuning of Emacs as Emacs Lisp, Common Lisp, C and C++ IDE, and a dedicated major mode for PowerLanguage (`.pwl` files).

**(5)** Markdown and org-mode files can be viewed in the browser, rendered like GitHub, with links between files and automatic reload, thanks to a small local viewer included in this repository: see [mdview](mdview/README.md). It has to be installed once per machine, with `mdview/install.sh`.

**(6)** Specific functions make it easy to work with pdf or zip files within Dired, to create a new Word, Excel or PowerPoint file in the current directory, to peek at the first and last lines of a file, or to get the size of a directory.

**(7)** Easy copy/paste with formatting from/to external applications.

**(8)** On Windows and WSL, the current buffer can be printed directly from Emacs (`C-c g` then `o`), with org-mode and Markdown rendered first on Windows.

**(9)** Cross-platform support: automatic detection of tools on Linux, platform-specific hydras for launching applications, and WSL-aware fallbacks.

**(10)** The loading time is quite short: < 3 s on my (standard) laptop, despite the 14K+ lines of code. Loading of many packages is deferred.

**(11)** Just after startup, a dedicated buffer provides a summary of the initialization process, the time spent loading each package, and executing each section of the init files. In case of initialization slowdown, this makes analysis easier.

**(12)** A buffer with buttons allows for easy testing of themes.

**(13)** A buffer with buttons allows for easy testing of fonts.

Any comment? Open an [issue](https://github.com/occisn/emacs-config/issues), or start a discussion [here](https://github.com/occisn/emacs-config/discussions) or [at profile level](https://github.com/occisn/occisn/discussions).

## Function keys

| Key | Effect |
|-----|--------|
| `F1` | Open the main init file (`init.el`) |
| `F2` | Open Claude Code in an Emacs buffer, in the `claude-sandbox` local repo, from anywhere (`quick-claude`); with `C-u`, in the Downloads directory |
| `F3` / `F4` | Emacs keyboard macros (default bindings) |
| `F5` | Activate the `Commun` directory with Projectile (`my/activate-Commun-projectile`) |
| `F6` | Read a Calc macro (`my/calc-read-macro`) |
| `F7` | Select markdown code block and read Calc macro (`my/calc-select-markdown-code-and-read-calc-macro`) |
| `F8` | Insert today's date as `YYYY-MM-DD` |
| `M-F8` | Insert today's date in French, with the day of the week |
| `C-F8` | In org-mode, insert a meeting-notes skeleton (`#+TITLE:`, `#+DATE:`, `Participants:`) |
| `F9` | Open Dired at the root of the main project |
| `F10` | Open the `F10` file |
| `S-F10` | Open the personal todo file (`F10-file-perso`), whatever the context |
| `F11` | Toggle full screen (default binding) |
| `F12` | Open the temporary `F12` file |

(end of README)
