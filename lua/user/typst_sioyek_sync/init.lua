local process = require("user.typst_sioyek_sync.process")
local control = require("user.typst_sioyek_sync.control")
local data = require("user.typst_sioyek_sync.data")
local viewer = require("user.typst_sioyek_sync.sioyek")
local websocat = require("user.typst_sioyek_sync._websocat")

local M = {
  debug = false,
}

---@class State
---@field server { kill: fun() }
---@field ctrl { send: fun(msg: table), kill: fun() }
---@field data { kill: fun() }
---@field main_file string
---@field pdf string
---@field root string
---@field augroup integer
local state = nil

local function find_tinymist()
  local mason = vim.fn.expand("~/.local/share/nvim/mason/bin/tinymist")
  if vim.fn.executable(mason) == 1 then return mason end
  if vim.fn.executable("tinymist") == 1 then return "tinymist" end
  return nil
end

---Run `tinymist compile` to write a fresh PDF, then call on_done(ok).
---We do this from BufWritePost ourselves rather than relying on the LSP's
---exportPdf=onSave hook, which has been observed not to fire reliably.
---@param main_file string
---@param pdf string
---@param root string
---@param on_done fun(ok: boolean)
local function compile(main_file, pdf, root, on_done)
  local bin = find_tinymist()
  if not bin then on_done(false); return end
  vim.uv.spawn(bin, {
    args = { "compile", "--root", root, main_file, pdf },
  }, vim.schedule_wrap(function(code) on_done(code == 0) end))
end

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
  local group = vim.api.nvim_create_augroup("TypstSioyekSync", { clear = true })
  -- On save: compile the PDF ourselves (the LSP's exportPdf hook isn't
  -- reliable), then once it's on disk, ask tinymist preview to resolve
  -- cursor → page coords and tell Sioyek to jump.
  local function log(msg)
    if not M.debug then return end
    local f = io.open("/tmp/tss-debug.log", "a")
    if f then f:write(os.date("%H:%M:%S ") .. msg .. "\n"); f:close() end
  end
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    pattern = "*.typ",
    callback = function()
      log(string.format("BufWritePost fired buf=%s main=%s match=%s",
        vim.fn.expand("%:p"), state and state.main_file or "nil", tostring(buf_is_main())))
      if not buf_is_main() then return end
      local cur = vim.api.nvim_win_get_cursor(0)
      local buf = vim.api.nvim_get_current_buf()
      local content = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
      log(string.format("updateMemoryFile %d bytes", #content))
      control.update_memory_file(state.ctrl, state.main_file, content)
      compile(state.main_file, state.pdf, state.root, function(ok)
        log("compile " .. (ok and "ok" or "failed"))
        if not ok then
          vim.notify("typst-sioyek-sync: tinymist compile failed", vim.log.levels.WARN)
          return
        end
        if not buf_is_main() then return end
        log(string.format("panelScrollTo line=%d char=%d", cur[1] - 1, cur[2]))
        control.scroll_to(state.ctrl, state.main_file, cur[1] - 1, cur[2])
      end)
    end,
  })
  return group
end

function M.start()
  if state then vim.notify("TypstSioyekSync already running", vim.log.levels.WARN); return end
  if not viewer.is_installed() then
    vim.notify("sioyek not found (expected ~/.local/bin/sioyek or sioyek on PATH)", vim.log.levels.ERROR); return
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
      if M.debug then
        local f = io.open("/tmp/tss-debug.log", "a")
        if f then
          f:write(string.format("%s jump page=%d x=%.2f y=%.2f\n",
            os.date("%H:%M:%S"), jump.page, jump.x, jump.y))
          f:close()
        end
      end
      viewer.goto_page(pdf, jump.page, jump.x, jump.y)
    end)
    state = {
      server = server,
      ctrl = ctrl,
      data = d,
      main_file = main_file,
      pdf = pdf,
      root = root,
      augroup = setup_autocmds(),
    }
    viewer.open_pdf(pdf)
    vim.notify("TypstSioyekSync started", vim.log.levels.INFO)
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
  state = nil
  vim.notify("TypstSioyekSync stopped", vim.log.levels.INFO)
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
