-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here
vim.api.nvim_create_autocmd({
  "BufNewFile",
  "BufRead",
}, {
  pattern = "*.typ",
  callback = function()
    vim.bo.filetype = "typst"
    vim.bo.backupcopy = "yes"
  end,
})
-- Determine the project root; here we use the current working directory.
-- (You can use a more sophisticated project detection if desired.)
local function write_server_name()
  local project_root = vim.fn.getcwd()
  local socket_file = project_root .. "/.nvimsocket"
  -- Only write if the file does not already exist (so you don’t overwrite an active server)
  if vim.fn.filereadable(socket_file) == 0 then
    local servername = vim.v.servername -- Neovim’s server name
    local f = io.open(socket_file, "w")
    if f then
      f:write(servername)
      f:close()
    else
      print("Could not open " .. socket_file .. " for writing")
    end
  end
end

vim.api.nvim_create_autocmd("BufReadPre", {
  pattern = { "*.tex", "*.typ" },
  callback = write_server_name,
})

-- Define a command to handle inverse search requests from Skim.
-- This command is invoked by your skim-inverse.sh script.
vim.api.nvim_create_user_command("TypstInverseSearch", function(opts)
  local args = opts.fargs
  if #args < 2 then
    print("Usage: TypstInverseSearch <line> <file>")
    return
  end
  local line = tonumber(args[1])
  local file = args[2]
  -- Open the file (if not already open) and jump to the requested line.
  vim.cmd("edit " .. file)
  vim.api.nvim_win_set_cursor(0, { line, 0 })
  -- Optionally, you can echo a message or set a mark here.
end, { nargs = "+" })

-- Disable make opening quickfix list
vim.api.nvim_create_autocmd("QuickFixCmdPost", {
  pattern = { "make" },
  callback = function()
    -- Override default quickfix popup behavior
  end,
})
