return {
  {
    -- Local, non-plugin module: register commands and ft keymaps via lazy `keys`/`cmd` that reference the user/ module.
    "typst-sioyek-sync.local",
    dir = vim.fn.stdpath("config") .. "/lua/user/typst_sioyek_sync",
    name = "typst-sioyek-sync",
    ft = "typst",
    config = function()
      vim.api.nvim_create_user_command("TypstSioyekStart", function()
        require("user.typst_sioyek_sync").start()
      end, { desc = "Start Typst → Sioyek live sync" })
      vim.api.nvim_create_user_command("TypstSioyekStop", function()
        require("user.typst_sioyek_sync").stop()
      end, { desc = "Stop Typst → Sioyek live sync" })
      vim.api.nvim_create_user_command("TypstSioyekSync", function()
        require("user.typst_sioyek_sync").sync_now()
      end, { desc = "Force one Typst → Sioyek sync" })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "typst",
        callback = function(ev)
          vim.keymap.set("n", "<localleader>lv", "<cmd>TypstSioyekStart<cr>",
            { buffer = ev.buf, desc = "Start Typst→Sioyek sync" })
          vim.keymap.set("n", "<localleader>ls", "<cmd>TypstSioyekStop<cr>",
            { buffer = ev.buf, desc = "Stop Typst→Sioyek sync" })
          vim.keymap.set("n", "<localleader>ll", "<cmd>TypstSioyekSync<cr>",
            { buffer = ev.buf, desc = "Force one Typst→Sioyek sync" })
        end,
      })
      vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = function()
          if require("user.typst_sioyek_sync").is_running() then
            require("user.typst_sioyek_sync").stop()
          end
        end,
      })
    end,
  },
}
