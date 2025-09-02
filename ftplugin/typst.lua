-- File: lua/user/ftplugins/typst.lua
--
-- This file integrates our custom Typst compiler and viewer modules
-- into LazyVim. It will be loaded automatically for files with filetype "typst".
--
-- Require our modules:
local typst_compiler = require("user.typst_compiler")
local typst_viewer = require("user.typst_viewer")

-- Setup the Typst compiler module with your desired options.
typst_compiler.setup({
  compile_cmd = "typst compile %s %s", -- Command template; first %s = source, second = output PDF.
  pdf_viewer_cmd = "open -a Skim %s", -- (For macOS: adjust if needed.) This is used by the compiler to launch/reload the PDF.
  file_pattern = "*.typ", -- Files to watch (if you use a different extension, change here).
  out_dir = "", -- (Optional) set an output directory if your workflow requires it.
  continuous = true, -- Default mode: continuous compilation.
  callback = true, -- Run the callback after compile.
  silent = false, -- Whether to suppress info messages.
})

-- Setup the Typst viewer module. (This wraps the Skim-specific integration.)
typst_viewer.setup({
  pdf_viewer_cmd = "open -a Skim %s", -- Command to open the PDF; change as needed.
  automatic = true, -- When called via the compiler callback, automatically open the PDF.
  sync = true, -- Also perform a sync (inverse search) on compile.
  activate = true, -- Bring Skim to the foreground.
  reading_bar = false, -- Optional: show reading bar.
  no_select = false, -- Optional: keep selection enabled.
})

-- (Optional) Create a helper function to trigger the viewer callback.
-- You can call this in your compiler callback if you want to have the PDF updated.
-- For example, modify your compiler callback (in typst_compiler.lua) so that on success
-- it also calls:
--
--   require("user.typst_viewer").viewer_compiler_callback(pdf)
--
-- Alternatively, you can set an autocommand that listens for a custom user event.
--
-- For simplicity here, we assume you call it manually or extend the callback.

-- Map a key to toggle continuous compilation.
-- (This mapping is already set up by typst_compiler.setup, but you can override or add another.)
vim.api.nvim_set_keymap("n", "<localleader>ll", ":TypstToggleCompile<CR>", { noremap = true, silent = true })

-- (Optional) If you want to immediately open the output window for compiler messages,
-- you can set additional keymaps. For example, if you want a command to show the compiler output:
vim.api.nvim_create_user_command("TypstOutput", function()
  typst_compiler.output()
end, { desc = "Show Typst compiler output" })
