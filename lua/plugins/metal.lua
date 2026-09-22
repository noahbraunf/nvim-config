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
}
