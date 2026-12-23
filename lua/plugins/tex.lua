return {
  "lervag/vimtex",
  lazy = false, -- lazy-loading will disable inverse search
  config = function()
    vim.g.vimtex_mappings_disable = { ["n"] = { "K" } } -- disable `K` as it conflicts with LSP hover
    vim.g.vimtex_quickfix_method = vim.fn.executable("pplatex") == 1 and "pplatex" or "latexlog"
    vim.g.vimtex_quickfix_mode = 0

    vim.g.tex_flavor = "latex"
    vim.g.vimtex_view_method = "sioyek"
    -- Wrapper strips Qt 6.8.2 env vars that crash the Homebrew-Qt sioyek build.
    vim.g.vimtex_view_sioyek_exe = vim.fn.expand("~/.local/bin/sioyek")
    -- Sioyek splits the callback command on spaces; v:progpath may point into
    -- ~/Library/Application Support, so use Bob's space-free launcher.
    vim.g.vimtex_callback_progpath = vim.fn.expand("~/.local/share/bob/nvim-bin/nvim")
    vim.g.vimtex_compiler_latexmk = {
      out_dir = "build",
      options = {
        "-verbose",
        "-file-line-error",
        "-synctex=1",
        "-interaction=nonstopmode",
        "-shell-escape",
        "-bibtex",
        -- "-use-biber",
        '-pdflatex="pdflatex %O %S"',
      },
    }
    vim.g.Tex_DefaultTargetFormat = "pdf"
    vim.g.Tex_MultipleCompileFormats = "pdf,bibtex,pdf"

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

    -- Simple command-to-character replacements (e.g. \identity).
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

    -- Commands where command name and delimiters are replaced by opening,
    -- middle, and closing characters.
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

    vim.g.vimtex_motion_matchparen_enabled = 1
  end,
}
