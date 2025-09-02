return {
  {
    "stewartimel/Metal-Vim-Syntax-Highlighting",
    ft = "metal",
    init = function()
      -- detect .metal files as filetype “metal”
      vim.filetype.add({
        extension = {
          metal = "metal",
        },
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      -- ensure we have C/C++ parsers (Metal is C++-based)
      vim.list_extend(opts.ensure_installed, { "c", "cpp" })
      -- run the regex-based metal.vim highlighter in addition to TS
      opts.highlight.additional_vim_regex_highlighting = { "metal" }
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          -- treat metal as C-family so clangd will parse most MSL constructs
          filetypes = { "c", "cpp", "objc", "objcpp", "metal" },
        },
      },
    },
  },
}
