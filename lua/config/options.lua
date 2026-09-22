-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- PATH fix for mason: ~/.local/bin/python3 is a uv symlink that breaks
-- `python3 -m venv` (ensurepip fails). Prepend Homebrew Python so mason's
-- pypi installer finds a working python3.
vim.env.PATH = "/opt/homebrew/bin:" .. vim.env.PATH

-- Expose the nvim venv's bin to child processes (latexmk/pdflatex spawned by
-- vimtex) so minted can invoke `latexminted` without a global install.
vim.env.PATH = vim.fn.expand("~/.config/nvim/.venv/bin") .. ":" .. vim.env.PATH

-- Disable swap files
vim.o.swapfile = false

-- Modern Neovim 0.11+ options
vim.o.winborder = "rounded" -- global border for all floating windows
vim.o.pumborder = "rounded" -- border for completion popup menu
vim.o.exrc = true -- load project-local .nvim.lua config files

vim.g.python3_host_prog = os.getenv("HOME") .. "/.config/nvim/.venv/bin/python"
vim.g.lazyvim_blink_main = true
