-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here
local group = vim.api.nvim_create_augroup("user_autocmds", { clear = true })

vim.filetype.add({
  extension = {
    typ = "typst",
  },
})

vim.api.nvim_create_autocmd("FileType", {
  group = group,
  pattern = "typst",
  callback = function(event)
    vim.bo[event.buf].backupcopy = "yes"
  end,
})
-- Track files created by this instance, even if the working directory changes.
local socket_files = {}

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
      socket_files[socket_file] = servername
    else
      print("Could not open " .. socket_file .. " for writing")
    end
  end
end

vim.api.nvim_create_autocmd("BufReadPre", {
  group = group,
  pattern = { "*.tex", "*.typ" },
  callback = write_server_name,
})

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = group,
  callback = function()
    for socket_file, servername in pairs(socket_files) do
      local f = io.open(socket_file, "r")
      if f then
        local contents = f:read("*a")
        f:close()
        if contents == servername then
          os.remove(socket_file)
        end
      end
    end
  end,
})

-- Define a command to handle inverse search requests from an external PDF viewer.
-- Usage: nvim --server <socket> --remote-send ':TypstInverseSearch <line> <file><CR>'
vim.api.nvim_create_user_command("TypstInverseSearch", function(opts)
  local args = opts.fargs
  if #args < 2 then
    print("Usage: TypstInverseSearch <line> <file>")
    return
  end
  local line = tonumber(args[1])
  local file = args[2]
  -- Open the file (if not already open) and jump to the requested line.
  vim.cmd.edit({ args = { file } })
  vim.api.nvim_win_set_cursor(0, { line, 0 })
  -- Optionally, you can echo a message or set a mark here.
end, { nargs = "+", force = true })
