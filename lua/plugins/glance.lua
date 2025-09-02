-- lua/plugins/glance.lua
return {
  -- Add glance.nvim
  {
    "DNLHC/glance.nvim",
    opts = {
      detached = function(winid)
        return vim.api.nvim_win_get_width(winid) < 100
      end,
      border = { enable = true },
      use_trouble_qf = true,
      hooks = {
        before_open = function(results, open, jump, method)
          if #results == 1 then
            jump(results[1]) -- argument is optional
          else
            open(results) -- argument is optional
          end
        end,
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = { "DNLHC/glance.nvim" },
    opts = function()
      local Keys = require("lazyvim.plugins.lsp.keymaps").get()
    -- stylua: ignore
    vim.list_extend(Keys, {
      { "gd", "<cmd>Glance definitions<cr>", desc = "Goto Definition", has = "definition" },
      { "gr", "<cmd>Glance references<cr>", desc = "References", nowait = true },
      { "gI", "<cmd>Glance implementations<cr>", desc = "Goto Implementation" },
      { "gy", "<cmd>Glance typedefs<cr>", desc = "Goto T[y]pe Definition" },
    })
    end,
  },
}
