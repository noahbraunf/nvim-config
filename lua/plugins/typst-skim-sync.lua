return {
  {
    -- Local, non-plugin module: register commands and ft keymaps via lazy `keys`/`cmd` that reference the user/ module.
    "typst-skim-sync.local",
    dir = vim.fn.stdpath("config") .. "/lua/user/typst_skim_sync",
    name = "typst-skim-sync",
    ft = "typst",
    config = function()
      vim.api.nvim_create_user_command("TypstSkimStart", function()
        require("user.typst_skim_sync").start()
      end, { desc = "Start Typst → Skim live sync" })
      vim.api.nvim_create_user_command("TypstSkimStop", function()
        require("user.typst_skim_sync").stop()
      end, { desc = "Stop Typst → Skim live sync" })
      vim.api.nvim_create_user_command("TypstSkimSync", function()
        require("user.typst_skim_sync").sync_now()
      end, { desc = "Force one Typst → Skim sync" })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "typst",
        callback = function(ev)
          vim.keymap.set("n", "<localleader>lv", "<cmd>TypstSkimStart<cr>",
            { buffer = ev.buf, desc = "Start Typst→Skim sync" })
          vim.keymap.set("n", "<localleader>ls", "<cmd>TypstSkimStop<cr>",
            { buffer = ev.buf, desc = "Stop Typst→Skim sync" })
          vim.keymap.set("n", "<localleader>ll", "<cmd>TypstSkimSync<cr>",
            { buffer = ev.buf, desc = "Force one Typst→Skim sync" })
        end,
      })
      vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = function()
          if require("user.typst_skim_sync").is_running() then
            require("user.typst_skim_sync").stop()
          end
        end,
      })
    end,
  },
}
