# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Neovim configuration built on top of [LazyVim](https://github.com/LazyVim/LazyVim). Bootstrap is `init.lua` → `lua/config/lazy.lua`, which imports `LazyVim/LazyVim` plus everything in `lua/plugins/`. Enabled LazyVim "extras" live in `lazyvim.json` — edit that file (not `lazy.lua`) to add or remove a language/UI extra.

## Layout

- `lua/config/{options,keymaps,autocmds}.lua` — overrides loaded automatically by LazyVim. Defaults are inherited from `lazyvim.config.*`; only deltas live here.
- `lua/plugins/*.lua` — each file returns a plugin spec or list of specs in lazy.nvim format. Plugin behavior is mostly tuned via `opts = {...}` merged into the LazyVim defaults.
- `ftplugin/<filetype>.lua` — buffer-local setup (currently `typst.lua`, all commented out).
- `lua/user/typst_{compiler,viewer}.lua` — a hand-rolled VimTeX-style continuous-compile + Skim-sync system for Typst. **Not currently wired in** (the loader in `lua/plugins/typst.lua` is commented out); `tinymist` LSP handles compile-on-save instead. Don't delete these without checking that the user actually wants them gone.
- `.venv/` — a uv-managed Python virtualenv that ships with this config. Holds `latexminted`, `pygmentize`, `pynvim`, and the Jupyter stack used by molten-nvim. `lua/config/options.lua` prepends `.venv/bin` to `PATH` so `latexmk`/`pdflatex` (spawned by vimtex) can find `latexminted` without a global install.

## Formatting / lint

- Lua: `stylua` with 2-space indent, 120 column width (`stylua.toml`).
- LaTeX: `latexindent -m -l` via `conform.nvim` (`lua/plugins/lsp.lua`).

## Conventions worth knowing before editing

- **Adding a plugin**: drop a new file in `lua/plugins/` returning `{ "owner/repo", opts = {...} }`. Don't touch `lazy-lock.json` by hand — let `:Lazy sync` regenerate it.
- **Adding/removing a LazyVim extra**: edit `lazyvim.json`'s `extras` list. The user has a *lot* of language extras enabled (clangd, ocaml, haskell, julia, rust, zig, tex, typst, …); assume they're intentional.
- **LSP overrides**: `lua/plugins/lsp.lua` is the single point that customizes server `opts.servers.<name>`. `zls` and `ocamllsp` are pinned with `mason = false` (use system install). `clangd`'s `filetypes` is extended to include `metal` (see `lua/plugins/metal.lua`).
- **Diagnostics UX**: virtual_text on current line only; toggle to virtual_lines via `<leader>uv` (defined in `lua/config/keymaps.lua`). When changing diagnostic config, mirror the toggle's two states.
- **Colorscheme**: `zenwritten` in light mode. `lua/plugins/colorscheme.lua` post-processes `DiagnosticVirtualText*` highlight groups to darken backgrounds. If you change the theme, that boost block likely needs to go too.
- **Mason PATH fix**: the first line of `options.lua` prepends `/opt/homebrew/bin` so mason's pypi installer doesn't pick up the user's `~/.local/bin/python3` (a uv shim that breaks `python3 -m venv`). Don't remove without an alternative.

## TeX/Typst writing setup (the bulk of the customization)

- **VimTeX** (`lua/plugins/tex.lua`): build dir `build/`, `-shell-escape`, `-bibtex`, sioyek viewer (`vimtex_view_method = "sioyek"`, exe = `~/.local/bin/sioyek` wrapper) with SyncTeX forward/inverse search. `K` is freed for LSP hover. Many quantum-mechanics math concealments are defined here (`\ket`, `\bra`, `\braket`, `\matrixel`, `\inner`, `\opinner`, `\comm`, `\acomm`, `\trace`, `\identity`, `\ketbra`) — preserve these when editing the file.
- **Tinymist** (Typst LSP, `lua/plugins/lsp.lua`): `exportPdf = "onSave"`, `formatterMode = "typstyle"`, `projectResolution = "lockDatabase"`.
- **Inverse search**: `autocmds.lua` writes `<cwd>/.nvimsocket` containing `v:servername` on `BufReadPre` of `*.tex`/`*.typ`, and exposes `:TypstInverseSearch <line> <file>` for an external viewer hook to call. `VimLeavePre` removes files created by this instance if their contents still match its recorded server address. The `.nvimsocket` file is intentional — leave it alone.
- **Typst filetype**: `*.typ` → `filetype=typst` with `backupcopy=yes` (set in `autocmds.lua`); needed so PDF viewers pick up file changes via inode-stable writes.
- **Typst → sioyek live sync** (`lua/user/typst_sioyek_sync/` + `lua/plugins/typst-sioyek-sync.lua`; formerly Skim-based, renamed 2026-11-24): forward-sync of cursor → PDF position in sioyek. Spawns headless `tinymist preview`, connects to its undocumented control + data plane websockets via `websocat`, parses `jump,<page> <x> <y>` lines from the data plane, drives sioyek via its CLI (`sioyek.lua`: `--reuse-window --nofocus --page N --yloc Y`, spawned detached and never waited on — a first launch *is* the viewer process and never exits). Started with `:TypstSioyekStart` / `<localleader>lv`. Tinymist's preview CLI flags (`--data-plane-host`, `--control-plane-host`) are hidden — if a tinymist upgrade breaks startup, check the host-line regex in `process.lua` and the message shapes against `crates/typst-preview/src/actor/editor.rs` of the new version. The `version.lua` module probes tinymist at spawn time and emits a `vim.notify` warning if outside the tested-good `0.15.x` range.

## Environment assumptions

- macOS (Darwin), sioyek for PDF viewing, built from `~/repos/sioyek` and launched via the `~/.local/bin/sioyek` wrapper (it unsets the shell's Qt 6.8.2 `QT_PLUGIN_PATH`/`QML2_IMPORT_PATH`, which otherwise crash the Homebrew-Qt build); the unwired `typst_{compiler,viewer}.lua` still reference Skim, kitty terminal (`image.nvim` backend = `kitty`, molten uses image.nvim for inline plots).
- Homebrew Python at `/opt/homebrew/bin/python3` is required for mason's pypi packages.
- `vim.o.exrc = true` is enabled — project-local `.nvim.lua` files will be auto-loaded (with the standard 0.9+ trust prompt). Be aware when editing in foreign repos.

## Python tooling note

The user uses `uv` exclusively for Python. Don't suggest `pip install` / `pipx` / `brew install <python-pkg>` — install into `.venv` with `uv pip install` or add to a `pyproject.toml` in the relevant project.
