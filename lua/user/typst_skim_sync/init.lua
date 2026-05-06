local process = require("user.typst_skim_sync.process")
local control = require("user.typst_skim_sync.control")
local data = require("user.typst_skim_sync.data")
local skim = require("user.typst_skim_sync.skim")
local websocat = require("user.typst_skim_sync._websocat")

local M = {}

---@class State
---@field server { kill: fun() }
---@field ctrl { send: fun(msg: table), kill: fun() }
---@field data { kill: fun() }
---@field main_file string
---@field pdf string
---@field augroup integer
---@field debounce_timer? userdata
local state = nil

---@param main_file string
---@return string
function M._pdf_path_for(main_file)
  return (main_file:gsub("%.typ$", ".pdf"))
end

---Returns true if the current buffer's path matches the file the sync session was started for.
---Prevents sending panelScrollTo/updateMemoryFiles for unrelated .typ buffers the user may open.
local function buf_is_main()
  return state and vim.fn.expand("%:p") == state.main_file
end

local function setup_autocmds()
  local group = vim.api.nvim_create_augroup("TypstSkimSync", { clear = true })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    pattern = "*.typ",
    callback = function()
      if not buf_is_main() then return end
      if state.debounce_timer then state.debounce_timer:stop(); state.debounce_timer:close() end
      state.debounce_timer = vim.uv.new_timer()
      state.debounce_timer:start(80, 0, vim.schedule_wrap(function()
        if not buf_is_main() then return end
        local cur = vim.api.nvim_win_get_cursor(0)
        control.scroll_to(state.ctrl, state.main_file, cur[1] - 1, cur[2])
        if state.debounce_timer then state.debounce_timer:close(); state.debounce_timer = nil end
      end))
    end,
  })
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    pattern = "*.typ",
    callback = function()
      if not buf_is_main() then return end
      local buf = vim.api.nvim_get_current_buf()
      local content = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
      control.update_memory_file(state.ctrl, state.main_file, content)
    end,
  })
  return group
end

function M.start()
  if state then vim.notify("TypstSkimSync already running", vim.log.levels.WARN); return end
  if not skim.is_installed() then
    vim.notify("Skim is not installed", vim.log.levels.ERROR); return
  end
  if not websocat.find() then
    vim.notify("websocat not found (install typst-preview.nvim or put websocat on PATH)", vim.log.levels.ERROR); return
  end
  if not (vim.fn.executable(vim.fn.expand("~/.local/share/nvim/mason/bin/tinymist")) == 1
       or vim.fn.executable("tinymist") == 1) then
    vim.notify("tinymist not found (run :Mason and install tinymist)", vim.log.levels.ERROR); return
  end
  local main_file = vim.fn.expand("%:p")
  if not main_file:match("%.typ$") then
    vim.notify("Not a typst buffer", vim.log.levels.ERROR); return
  end
  -- Tinymist refuses to start preview if main_file is not inside --root.
  -- Use cwd when it's an ancestor (matches the user's tinymist LSP config),
  -- otherwise fall back to the file's directory.
  local cwd = vim.fn.getcwd()
  local root = vim.startswith(main_file, cwd .. "/") and cwd or vim.fn.fnamemodify(main_file, ":h")
  local pdf = M._pdf_path_for(main_file)
  local server
  server = process.spawn(main_file, root, function(hosts)
    local ctrl = control.connect(hosts.control)
    local d = data.connect(hosts.data, function(jump)
      skim.goto_page(pdf, jump.page, jump.x, jump.y)
    end)
    state = {
      server = server,
      ctrl = ctrl,
      data = d,
      main_file = main_file,
      pdf = pdf,
      augroup = setup_autocmds(),
    }
    skim.open_pdf(pdf)
    vim.notify("TypstSkimSync started", vim.log.levels.INFO)
  end, function(code)
    if state then M.stop() end
    if code ~= 0 then vim.notify("tinymist preview exited with code " .. code, vim.log.levels.WARN) end
  end)
end

function M.stop()
  if not state then return end
  pcall(function() vim.api.nvim_del_augroup_by_id(state.augroup) end)
  pcall(state.data.kill)
  pcall(state.ctrl.kill)
  pcall(state.server.kill)
  if state.debounce_timer then pcall(function() state.debounce_timer:close() end) end
  state = nil
  vim.notify("TypstSkimSync stopped", vim.log.levels.INFO)
end

function M.sync_now()
  if not buf_is_main() then return end
  local cur = vim.api.nvim_win_get_cursor(0)
  control.scroll_to(state.ctrl, state.main_file, cur[1] - 1, cur[2])
end

function M.is_running()
  return state ~= nil
end

return M
