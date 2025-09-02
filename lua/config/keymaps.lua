-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
-- Define mappings using vim.keymap.set
-- Map <C-j> to delete blank lines below the cursor and restore the cursor position
vim.keymap.set("n", "<C-j>", "m`:silent +g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })

-- Map <C-k> to delete blank lines above the cursor and restore the cursor position
vim.keymap.set("n", "<C-k>", "m`:silent -g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })

-- Map <A-j> to add a blank line below the cursor in paste mode and restore cursor position
vim.keymap.set("n", "<A-j>", ":set paste<CR>m`o<Esc>``:set nopaste<CR>", { silent = true })

-- Map <A-k> to add a blank line above the cursor in paste mode and restore cursor position
vim.keymap.set("n", "<A-k>", ":set paste<CR>m`O<Esc>``:set nopaste<CR>", { silent = true })

vim.keymap.set("n", "<leader><CR>", ":make<CR>", { noremap = true, silent = true })
