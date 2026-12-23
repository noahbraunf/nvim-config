local websocat = require("user.typst_sioyek_sync._websocat")
local parser = require("user.typst_sioyek_sync.parser")
local M = {}

---Connect to the data plane.
---Calls on_jump({page, x, y}) for each `jump,` line received.
---Binary SVG render frames are dropped by the parser.
---@param host_port string
---@param on_jump fun(jump: { page: integer, x: number, y: number })
---@return { kill: fun() }
function M.connect(host_port, on_jump)
  local bin = assert(websocat.find(), "websocat not found")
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
  if not handle then
    close_all()
    error("vim.uv.spawn failed for websocat")
  end
  stdout:read_start(function(_, chunk)
    if not chunk then return end
    local jump = parser.parse_jump(chunk)
    if jump then vim.schedule(function() on_jump(jump) end) end
  end)
  stderr:read_start(function(_, _) end)
  return {
    kill = function()
      pcall(function() handle:kill("sigterm") end)
    end,
  }
end

return M
