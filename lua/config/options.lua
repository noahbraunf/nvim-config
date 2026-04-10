-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- PATH fix for mason: ~/.local/bin/python3 is a uv symlink that breaks
-- `python3 -m venv` (ensurepip fails). Prepend Homebrew Python so mason's
-- pypi installer finds a working python3.
vim.env.PATH = "/opt/homebrew/bin:" .. vim.env.PATH

-- Modern Neovim 0.11+ options
vim.o.winborder = "rounded" -- global border for all floating windows
vim.o.pumborder = "rounded" -- border for completion popup menu
vim.o.exrc = true -- load project-local .nvim.lua config files

vim.g.python3_host_prog = os.getenv("HOME") .. "/.config/nvim/.venv/bin/python"
vim.g.lazyvim_blink_main = true
vim.g.tex_flavor = "latex"
vim.g.vimtex_view_method = "skim"
vim.g.vimtex_view_skim_sync = 1
vim.g.vimtex_view_skim_activate = 1
vim.g.vimtex_compiler_latexmk = {
  options = {
    "-verbose",
    "-synctex=1",
    "-interaction=nonstopmode",
    "-shell-escape",
  },
}
vim.g.Tex_DefaultTargetFormat = "pdf"
vim.g.Tex_MultipleCompileFormats = "pdf,bibtex,pdf"
vim.g.vimtex_quickfix_method = "pplatex"
vim.g.vimtex_quickfix_mode = 0
vim.g.vimtex_syntax_conceal = {
  accents = 1,
  ligatures = 1,
  cites = 1,
  fancy = 1,
  spacing = 0,
  greek = 1,
  math_bounds = 1,
  math_delimiters = 1,
  math_fracs = 1,
  math_super_sub = 1,
  math_symbols = 1,
  sections = 1,
  styles = 1,
}
vim.g.vimtex_syntax_conceal_cites = {
  type = "brackets",
  icon = "[cite]",
  verbose = true,
}

-- This table handles simple command-to-character replacements.
-- It is used here for the `\identity` command.
vim.g.vimtex_syntax_custom_cmds = {
  {
    name = "identity",
    mathmode = true,
    concealchar = "𝕀", -- Replaces \identity with the symbol 𝕀
    opt = true, -- Acknowledges the optional argument (e.g., \identity[H])
    arg = false, -- Specifies that there is no mandatory argument
  },
  -- \ketbra{u}{v} -> |u⟩⟨v|
  { name = "ketbra", mathmode = true, args = "{%a}{%b}", conceal = "|%a⟩⟨%b|" },
  -- \trace[B]{A} -> tr_B(A) or tr(A) (Solution)
  { name = "trace", mathmode = true, args = "[%o]{%a}", conceal = "tr_{%o}(%a)" },
}

-- This table handles commands where the command name and delimiters
-- are replaced by opening, middle, and closing characters.
vim.g.vimtex_syntax_custom_cmds_with_concealed_delims = {
  -- \ket{v} -> |v⟩
  { name = "ket", nargs = 1, mathmode = true, cchar_open = "|", cchar_close = "⟩" },
  -- \bra{v} -> ⟨v|
  { name = "bra", nargs = 1, mathmode = true, cchar_open = "⟨", cchar_close = "|" },
  -- \braket{u}{v} -> ⟨u|v⟩
  { name = "braket", nargs = 2, mathmode = true, cchar_open = "⟨", cchar_mid = "|", cchar_close = "⟩" },
  -- \matrixel{u}{A}{v} -> ⟨u|A|v⟩
  { name = "matrixel", nargs = 3, mathmode = true, cchar_open = "⟨", cchar_mid = "|", cchar_close = "⟩" },
  -- \inner{u}{v} -> ⟨u,v⟩
  { name = "inner", nargs = 2, mathmode = true, cchar_open = "⟨", cchar_mid = ",", cchar_close = "⟩" },
  -- \opinner{A}{B} -> ⟨A,B⟩
  { name = "opinner", nargs = 2, mathmode = true, cchar_open = "⟨", cchar_mid = ",", cchar_close = "⟩" },
  -- \comm{A}{B} -> [A,B]
  { name = "comm", nargs = 2, mathmode = true, cchar_open = "[", cchar_mid = ",", cchar_close = "]" },
  -- \acomm{A}{B} -> {A,B}
  { name = "acomm", nargs = 2, mathmode = true, cchar_open = "{", cchar_mid = ",", cchar_close = "}" },
}

vim.g.vimtex_compiler_latexmk = {
  out_dir = "build",
}

vim.g.vimtex_motion_matchparen_enabled = 1
