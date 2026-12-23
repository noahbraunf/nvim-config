local version = require("user.typst_sioyek_sync.version")
local M = {}

local function find_tinymist()
  local mason = vim.fn.expand("~/.local/share/nvim/mason/bin/tinymist")
  if vim.fn.executable(mason) == 1 then return mason end
  if vim.fn.executable("tinymist") == 1 then return "tinymist" end
  return nil
end

---Pure: scan a chunk of tinymist stdout/stderr for host:port lines.
---Returns whatever it finds; caller accumulates across chunks.
---@param chunk string
---@return { control?: string, data?: string }
function M._scan_hosts(chunk)
  local out = {}
  if not chunk then return out end
  for line in chunk:gmatch("[^\n]+") do
    local c = line:match("[Cc]ontrol plane? server listening on:%s*([%d%.]+:%d+)")
           or line:match("[Cc]ontrol panel server listening on:%s*([%d%.]+:%d+)")
    if c then out.control = c end
    local d = line:match("[Dd]ata plane server listening on:%s*([%d%.]+:%d+)")
    if d then out.data = d end
  end
  return out
end

---Spawn `tinymist preview` for the given main file.
---Calls `on_ready({control, data})` once both planes have logged a port.
---@param main_file string
---@param root string
---@param on_ready fun(hosts: { control: string, data: string })
---@param on_exit? fun(code: integer)
---@return { kill: fun() }
function M.spawn(main_file, root, on_ready, on_exit)
  local bin = assert(find_tinymist(), "tinymist not found in mason or PATH")
  version.probe(bin) -- warns on unsupported range; never blocks
  local stdout = assert(vim.uv.new_pipe())
  local stderr = assert(vim.uv.new_pipe())
  local args = {
    "preview", "--no-open",
    "--data-plane-host", "127.0.0.1:0",
    "--control-plane-host", "127.0.0.1:0",
    "--static-file-host", "127.0.0.1:0",
    "--root", root,
    main_file,
  }
  local control_host, data_host, ready_called = nil, nil, false
  local function maybe_ready()
    if control_host and data_host and not ready_called then
      ready_called = true
      vim.schedule(function() on_ready({ control = control_host, data = data_host }) end)
    end
  end
  local function on_chunk(chunk)
    local hits = M._scan_hosts(chunk)
    if hits.control then control_host = hits.control end
    if hits.data then data_host = hits.data end
    maybe_ready()
  end
  local handle, pid
  local function close_pipes()
    pcall(function() if not stdout:is_closing() then stdout:read_stop(); stdout:close() end end)
    pcall(function() if not stderr:is_closing() then stderr:read_stop(); stderr:close() end end)
  end
  handle, pid = vim.uv.spawn(bin, {
    args = args,
    stdio = { nil, stdout, stderr },
  }, function(code)
    close_pipes()
    pcall(function() if handle and not handle:is_closing() then handle:close() end end)
    if on_exit then vim.schedule(function() on_exit(code) end) end
  end)
  assert(handle, "vim.uv.spawn failed for tinymist")
  stdout:read_start(function(_, data) if data then on_chunk(data) end end)
  stderr:read_start(function(_, data) if data then on_chunk(data) end end)
  return {
    pid = pid,
    kill = function()
      pcall(function() handle:kill("sigterm") end)
      -- exit callback above will close pipes and the handle
    end,
  }
end

return M
