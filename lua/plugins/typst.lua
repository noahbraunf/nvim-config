return {

  -- {
  --   "typst_compiler", -- if you wrap this as your own plugin module
  --   dir = "~/.config/nvim/lua/user/typst_compiler.lua",
  --   ft = "typst",
  --   config = function()
  --     require("user.typst_compiler").setup({
  --       pdf_viewer_cmd = "open -a Skim %s", -- adjust as needed for your OS/viewer
  --       compile_cmd = "typst compile %s %s", -- you can override if desired
  --       file_pattern = "*.typ",
  --     })
  --   end,
  -- },
  -- {
  --   "typst_viewer",
  --   dir = "~/.config/nvim/lua/user/typst_viewer.lua",
  -- },
  {
    "williamboman/mason.nvim",
    opts = {
      ensure_installed = {
        "tinymist",
      },
    },
  },
}
