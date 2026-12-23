return {
  -- {
  --   "L3MON4D3/LuaSnip",
  --   --   lazy = false,
  --   config = function()
  --     require("luasnip.loaders.from_lua").load({ paths = "~/.config/nvim/LuaSnip/" })
  --     require("luasnip").config.setup({
  --       update_events = "TextChanged,TextChangedI",
  --       enable_autosnippets = true,
  --     })
  --   end,
  -- },
  {
    "evesdropper/luasnip-latex-snippets.nvim",
  },
  {
    "saghen/blink.cmp",
    dependencies = { "saghen/blink.lib" },
    build = function()
      require("blink.cmp").build():pwait(60000)
    end,
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = {
      -- highlight = {
      --   -- sets the fallback highlight groups to nvim-cmp's highlight groups
      --   -- useful for when your theme doesn't support blink.cmp
      --   -- will be removed in a future release, assuming themes add support
      --   use_nvim_cmp_as_default = false,
      -- },
      -- set to 'mono' for 'Nerd Font Mono' or 'normal' for 'Nerd Font'
      -- adjusts spacing to ensure icons are aligned
      snippets = {
        preset = "luasnip",
      },
      completion = {
        ghost_text = {
          enabled = false,
        },
        list = {
          selection = {
            preselect = function()
              local line = vim.api.nvim_get_current_line()
              local is_doc = line:match("^%s*///[^/]") or line:match("^%s*///$") or line:match("^%s*//!")
              -- Let Tab jump between doc fields until a completion is explicitly selected.
              return not (
                vim.bo.filetype == "zig"
                and is_doc
                and require("blink.cmp").snippet_active({ direction = 1 })
              )
            end,
          },
        },
      },
      keymap = {
        preset = "super-tab",
        ["<Tab>"] = {
          function(cmp)
            if cmp.snippet_active() then
              return cmp.accept()
            else
              return cmp.select_and_accept()
            end
          end,
          LazyVim.cmp.map({ "snippet_forward", "fallback" }),
          "fallback",
        },
      },
    },
  },
}
