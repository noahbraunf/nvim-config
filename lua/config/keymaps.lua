-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Delete blank lines below/above cursor
vim.keymap.set("n", "<C-j>", "m`:silent +g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })
vim.keymap.set("n", "<C-k>", "m`:silent -g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })

vim.keymap.set("n", "<leader><CR>", ":make<CR>", { noremap = true, silent = true })

-- Toggle diagnostic virtual lines (0.11, replaces lsp_lines.nvim)
Snacks.toggle({
  name = "Diagnostic Virtual Lines",
  get = function()
    return vim.diagnostic.config().virtual_lines ~= false
  end,
  set = function(state)
    if state then
      vim.diagnostic.config({ virtual_lines = true, virtual_text = false })
    else
      vim.diagnostic.config({
        virtual_lines = false,
        virtual_text = { current_line = true, spacing = 4, source = "if_many", prefix = "icons" },
      })
    end
  end,
}):map("<leader>uv")

-- :lsp command (0.12) — unified LSP management
vim.keymap.set("n", "<leader>cL", "<cmd>lsp<cr>", { desc = "LSP Management" })

-- Built-in Undotree (0.12)
vim.keymap.set("n", "<leader>U", function()
  vim.cmd.packadd("nvim.undotree")
  vim.cmd("Undotree")
end, { desc = "Undotree" })

-- Built-in DiffTool (0.12)
vim.keymap.set("n", "<leader>gD", function()
  vim.cmd.packadd("nvim.difftool")
  vim.cmd("DiffTool")
end, { desc = "DiffTool" })

-- Treesitter incremental node selection (0.12)
-- ]n/[n for next/prev sibling work natively in visual mode.
-- <Tab>/<S-Tab> expand/shrink selection via treesitter API (avoids mini.ai conflict with an/in).
vim.keymap.set("x", "<Tab>", function()
  local node = vim.treesitter.get_node()
  if node then
    local parent = node:parent()
    if parent then
      local sr, sc, er, ec = parent:range()
      vim.api.nvim_buf_set_mark(0, "<", sr + 1, sc, {})
      vim.api.nvim_buf_set_mark(0, ">", er + 1, ec - 1, {})
      vim.cmd("normal! gv")
    end
  end
end, { desc = "Expand TS Selection" })

vim.keymap.set("x", "<S-Tab>", function()
  local node = vim.treesitter.get_node()
  if node then
    local child = node:child(0)
    if child then
      local sr, sc, er, ec = child:range()
      vim.api.nvim_buf_set_mark(0, "<", sr + 1, sc, {})
      vim.api.nvim_buf_set_mark(0, ">", er + 1, ec - 1, {})
      vim.cmd("normal! gv")
    end
  end
end, { desc = "Shrink TS Selection" })
