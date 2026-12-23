-- Sioyek bridge: drives a single running sioyek instance via its CLI.
--
-- A second `sioyek ...` invocation forwards its arguments to the running
-- instance over a local socket and exits immediately. When no instance is
-- running, the spawned process *becomes* the viewer and never exits, so we
-- must never block on it (unlike the old osascript/Skim bridge).
--
-- Coordinates: sioyek's --page/--yloc are in the same space tinymist emits
-- (PDF points, top-left origin), so no y-flip is needed. sioyek centers the
-- target y vertically in the viewport, which already leaves context above
-- the line. --xloc is deliberately omitted: setting it centers the view
-- horizontally on the cursor's x and shifts the page sideways.
local M = {}

---Resolve the sioyek executable. Prefers the ~/.local/bin wrapper, which
---strips Qt env vars that would make the Homebrew-Qt build crash.
---@return string?
function M.exe()
  local wrapper = vim.fn.expand("~/.local/bin/sioyek")
  if vim.fn.executable(wrapper) == 1 then return wrapper end
  if vim.fn.executable("sioyek") == 1 then return "sioyek" end
  return nil
end

---Pure: argv that opens (or focuses) a PDF in the running instance.
---@param exe string
---@param pdf_path string
---@return string[]
function M._build_open_args(exe, pdf_path)
  return { exe, "--reuse-window", pdf_path }
end

---Pure: argv that jumps to (page, y) without stealing focus from the terminal.
---@param exe string
---@param pdf_path string
---@param page integer 1-based
---@param y number pt from the top of the page
---@return string[]
function M._build_goto_args(exe, pdf_path, page, y)
  return {
    exe,
    "--reuse-window",
    "--nofocus",
    "--page",
    tostring(page),
    "--yloc",
    string.format("%.2f", y),
    pdf_path,
  }
end

---Spawn without waiting. detach=true keeps a freshly launched viewer alive
---after nvim exits. Returns true if the process started.
---@param argv string[]
---@return boolean
local function spawn(argv)
  local ok = pcall(vim.system, argv, { detach = true, stdout = false, stderr = false })
  return ok
end

---@return boolean
function M.is_installed()
  return M.exe() ~= nil
end

---@param pdf_path string
---@return boolean
function M.open_pdf(pdf_path)
  local exe = M.exe()
  return exe ~= nil and spawn(M._build_open_args(exe, pdf_path))
end

---Jump sioyek to (page, x, y). Page is 1-based; x/y are tinymist frame-space pt.
---x is accepted for interface parity with the jump payload but unused (see header).
---@param pdf_path string
---@param page integer
---@param x number
---@param y number
---@return boolean
function M.goto_page(pdf_path, page, x, y)
  local _ = x
  local exe = M.exe()
  return exe ~= nil and spawn(M._build_goto_args(exe, pdf_path, page, y))
end

return M
