return {
  {
    "3rd/image.nvim",
    event = "VeryLazy",
    build = false,
    opts = {
      backend = "kitty",
      processor = "magick_cli",
      integrations = {
        markdown = {
          enabled = true,
          clear_in_insert_mode = false,
          download_remote_images = true,
          only_render_image_at_cursor = false,
          filetypes = { "markdown", "vimwiki", "quarto" }, -- markdown extensions (ie. quarto) can go here
        },
        neorg = {
          enabled = true,
          clear_in_insert_mode = false,
          download_remote_images = true,
          only_render_image_at_cursor = false,
          filetypes = { "norg" },
        },
      },
      max_width = nil,
      max_height = nil,
      max_width_window_percentage = nil,
      max_height_window_percentage = 50,
      kitty_method = "normal",
    },
  },
  {
    "hmdfrds/focal.nvim",
    event = "VeryLazy",
    dependencies = { "3rd/image.nvim" },
    opts = {},
    -- init = function()
    --   require("focal").register_source({
    --     filetype = "my_explorer",
    --     get_path = function()
    --       return require("my_explorer").get_file_under_cursor()
    --     end,
    --   })
    -- end,
  },
}
