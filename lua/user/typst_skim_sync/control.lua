local M = {}

local function find_websocat()
  -- typst-preview.nvim downloads websocat into its data dir; reuse it.
  local candidates = {
    vim.fn.stdpath("data") .. "/typst-preview/websocat.aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat_aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat",
  }
  for _, p in ipairs(candidates) do
    if vim.fn.executable(p) == 1 then return p end
  end
  if vim.fn.executable("websocat") == 1 then return "websocat" end
  return nil
end

---Connect to the control plane and return a handle.
---@param host_port string e.g. "127.0.0.1:23626"
---@return { send: fun(msg: table), kill: fun() }
function M.connect(host_port)
  local bin = assert(find_websocat(), "websocat not found")
  local stdin = assert(vim.uv.new_pipe())
  local stdout = assert(vim.uv.new_pipe())
  local stderr = assert(vim.uv.new_pipe())
  local handle
  local function close_all()
    pcall(function() if not stdin:is_closing() then stdin:close() end end)
    pcall(function() if not stdout:is_closing() then stdout:read_stop(); stdout:close() end end)
    pcall(function() if not stderr:is_closing() then stderr:read_stop(); stderr:close() end end)
    pcall(function() if handle and not handle:is_closing() then handle:close() end end)
  end
  handle = vim.uv.spawn(bin, {
    args = { "-B", "10485760", "--origin", "http://localhost", "ws://" .. host_port .. "/" },
    stdio = { stdin, stdout, stderr },
  }, function(_) close_all() end)
  assert(handle, "vim.uv.spawn failed for websocat")
  stdout:read_start(function(_, _) end)  -- drain; control plane responses are not used in v1
  stderr:read_start(function(_, _) end)
  return {
    send = function(msg)
      stdin:write(vim.json.encode(msg) .. "\n")
    end,
    kill = function()
      pcall(function() handle:kill("sigterm") end)
    end,
  }
end

---Pure: build a `panelScrollTo` message. line/character are 0-indexed.
---@param filepath string
---@param line integer
---@param character integer
---@return table
function M.build_panel_scroll_to(filepath, line, character)
  return { event = "panelScrollTo", filepath = filepath, line = line, character = character }
end

---Pure: build an `updateMemoryFiles` message for a single file.
---@param filepath string
---@param content string
---@return table
function M.build_update_memory_file(filepath, content)
  return { event = "updateMemoryFiles", files = { [filepath] = content } }
end

---Convenience: send `panelScrollTo`.
---@param ctrl { send: fun(msg: table) }
function M.scroll_to(ctrl, filepath, line, character)
  ctrl.send(M.build_panel_scroll_to(filepath, line, character))
end

---Convenience: send `updateMemoryFiles` with a single file.
---@param ctrl { send: fun(msg: table) }
function M.update_memory_file(ctrl, filepath, content)
  ctrl.send(M.build_update_memory_file(filepath, content))
end

return M
