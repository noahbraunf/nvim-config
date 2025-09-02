-- File: lua/user/typst_compiler.lua
--
-- This module implements continuous (and single-shot) Typst compilation
-- in Neovim—mimicking VimTeX’s compiler architecture.
--
-- It defines buffer-local user commands and mappings (such as :TypstCompile,
-- :TypstCompileSS, :TypstStop, etc.), and sets up a “compiler object” per buffer.
-- The compiler object (instantiated via init_compiler) runs an asynchronous job
-- that executes the Typst compile command (e.g. "typst compile <source> <output.pdf>")
-- and calls a callback function on exit (with status 1=compiling, 2=success, 3=failure).
--
-- It also mimics output-window management via an output_factory.
--
-- Usage example (in your LazyVim config):
--
-- {
--   "yourusername/typst_compiler.nvim",  -- if you package this as your own plugin;
--   ft = "typst",
--   config = function()
--     require("user.typst_compiler").setup({
--       compile_cmd    = "typst compile %s %s",
--       pdf_viewer_cmd = "open -a Skim %s",  -- or another command for your OS/viewer
--       file_pattern   = "*.typ",
--       -- you can also set out_dir, continuous mode flag, etc.
--     })
--   end,
-- }
--
-- Then, in a Typst file, the default mappings will be available.
--
-- Maintainer: Your Name
-- (Inspired by VimTeX's compiler.vim by Karl Yngve Lervåg)

local M = {}

-- Default configuration. Users can override via setup().
M.config = {
  -- The command template for compilation.
  -- It must have two %s placeholders: one for the source file and one for the output PDF.
  compile_cmd = "typst compile %s %s",
  -- (Optional) Command to open or refresh your PDF viewer after a successful compile.
  pdf_viewer_cmd = nil, -- e.g. "open -a Skim %s"
  -- File pattern to use for autocommands.
  file_pattern = "*.typ",
  -- Default output directory (if any)
  out_dir = "",
  -- Whether to run continuous compilation by default.
  continuous = true,
  -- Whether to invoke the callback (for quickfix, logging, etc.)
  callback = true,
  -- (Optional) Silent flag: if true, suppress info messages.
  silent = false,
}

-- Module state: per-buffer state is stored in b:typst_compiler.
-- (For simplicity, our module assumes that each Typst file sets b:typst_compiler.)
--
-- Helper: set up buffer-local compiler state.
local function init_buffer_state()
  if vim.b.typst_compiler == nil then
    vim.b.typst_compiler = {
      enabled = true,
      -- Fill these in by your project-detection logic:
      root = vim.fn.getcwd(),
      tex = vim.fn.expand("%:p"),
      base = vim.fn.expand("%:t:r"),
      name = vim.fn.expand("%:t"),
      -- The compiler object will be assigned here later.
      compiler = nil,
      output = vim.fn.expand("%:r") .. ".log", -- example output file (if any)
    }
  end
end

--------------------------------------------------------------------------------
-- Initialization functions
--------------------------------------------------------------------------------

--- Initialize the buffer with user commands and mappings.
function M.init_buffer()
  if not vim.g.typst_compiler_enabled then
    return
  end
  init_buffer_state()

  -- Define user commands
  vim.api.nvim_buf_create_user_command(0, "TypstCompile", function(opts)
    M.compile(opts.args)
  end, { nargs = "*", desc = "Start continuous Typst compilation" })

  vim.api.nvim_buf_create_user_command(0, "TypstCompileSS", function(opts)
    M.compile_ss(opts.args)
  end, { nargs = "*", desc = "Run a single-shot Typst compilation" })

  vim.api.nvim_buf_create_user_command(0, "TypstCompileSelected", function(opts)
    M.compile_selected("command")
  end, { range = true, desc = "Compile selected lines" })

  vim.api.nvim_buf_create_user_command(0, "TypstCompileOutput", function()
    M.output()
  end, { desc = "Show Typst compiler output" })

  vim.api.nvim_buf_create_user_command(0, "TypstStop", function()
    M.stop()
  end, { desc = "Stop Typst compilation" })

  vim.api.nvim_buf_create_user_command(0, "TypstStopAll", function()
    M.stop_all()
  end, { desc = "Stop all Typst compilers" })

  vim.api.nvim_buf_create_user_command(0, "TypstClean", function(opts)
    M.clean(opts.bang == "!" or false)
  end, { bang = true, desc = "Clean auxiliary files" })

  vim.api.nvim_buf_create_user_command(0, "TypstStatus", function(opts)
    M.status(opts.args)
  end, { nargs = "?", desc = "Show Typst compiler status" })

  -- Define mappings (using <Plug> style so that they can be overridden)
  vim.keymap.set("n", "<Plug>(typst-compile)", function()
    M.compile()
  end, { buffer = true, silent = true })
  vim.keymap.set("n", "<Plug>(typst-compile-ss)", function()
    M.compile_ss()
  end, { buffer = true, silent = true })
  vim.keymap.set("n", "<Plug>(typst-stop)", function()
    M.stop()
  end, { buffer = true, silent = true })
  vim.keymap.set("n", "<Plug>(typst-clean)", function()
    M.clean(false)
  end, { buffer = true, silent = true })
  vim.keymap.set("n", "<Plug>(typst-status)", function()
    M.status(false)
  end, { buffer = true, silent = true })

  -- (Optionally, add mappings for compile-selected in visual mode.)
  vim.keymap.set("x", "<Plug>(typst-compile-selected)", function()
    M.compile_selected("visual")
  end, { buffer = true, silent = true })

  -- You can also map these commands to your preferred key; for example:
  vim.keymap.set("n", "<localleader>ll", ":TypstToggleCompile<CR>", { noremap = true, silent = true })

  vim.notify("Typst compiler (buffer) initialized", vim.log.levels.INFO)
end

--- Initialize the compiler state for the buffer.
-- Mimics vimtex#compiler#init_state(state)
function M.init_state(state)
  if not vim.g.typst_compiler_enabled then
    return
  end
  init_buffer_state()
  -- In VimTeX, the compiler object is created by a helper s:init_compiler.
  vim.b.typst_compiler.compiler = M.init_compiler({
    file_info = {
      root = state.root or vim.b.typst_compiler.root,
      target = state.tex or vim.b.typst_compiler.tex,
      target_name = state.name or vim.b.typst_compiler.name,
      target_basename = state.base or vim.b.typst_compiler.base,
      jobname = state.name or vim.b.typst_compiler.name,
    },
    out_dir = M.config.out_dir,
    continuous = M.config.continuous,
    callback = M.config.callback,
  })
end

--------------------------------------------------------------------------------
-- Callback function (mirroring vimtex#compiler#callback)
--------------------------------------------------------------------------------

function M.callback(status)
  -- Status codes:
  -- 1: Compilation cycle has started
  -- 2: Compilation complete – success
  -- 3: Compilation complete – failed
  if vim.b.typst_compiler == nil then
    return
  end
  -- (Optional) pause any output window updates.
  if status == 1 then
    if vim.fn.exists("#User#TypstEventCompiling") == 1 then
      vim.cmd("doautocmd User TypstEventCompiling")
    end
  elseif status == 2 then
    if not M.config.silent then
      vim.notify("Typst compilation completed", vim.log.levels.INFO)
    end
    -- (Optionally) update packages, syntax, etc.
    M.qf_open()
    if vim.fn.exists("#User#TypstEventCompileSuccess") == 1 then
      vim.cmd("doautocmd User TypstEventCompileSuccess")
    end
  elseif status == 3 then
    if not M.config.silent then
      vim.notify("Typst compilation failed!", vim.log.levels.ERROR)
    end
    M.qf_open()
    if vim.fn.exists("#User#TypstEventCompileFailed") == 1 then
      vim.cmd("doautocmd User TypstEventCompileFailed")
    end
  end
end

--------------------------------------------------------------------------------
-- Compilation functions
--------------------------------------------------------------------------------

-- Compile (continuous mode) – toggles the compiler.
function M.compile(args)
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  if M.is_running() then
    M.stop()
  else
    M.start(args)
  end
end

-- Single-shot compilation.
function M.compile_ss(args)
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  if M.is_running() then
    vim.notify("Compiler is already running", vim.log.levels.INFO)
    return
  end
  M.start(args, false)
  if not M.config.silent then
    vim.notify("Compiler started in background (single-shot)", vim.log.levels.INFO)
  end
end

-- Compile a selected range (for visual or command mode selections).
function M.compile_selected(mode)
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  local state = M.selection_to_texfile(mode) -- You must implement this function as needed.
  if not state then
    return
  end
  local compiler = M.init_compiler({
    file_info = {
      root = state.root,
      target = state.tex,
      target_name = state.name,
      target_basename = state.base,
      jobname = state.name,
    },
    out_dir = "",
    continuous = false,
    callback = false,
  })
  vim.notify("Compiling selected lines ...", vim.log.levels.INFO)
  compiler:start()
  compiler:wait()
  if M.qf_inquire(state.tex) then
    vim.notify("Compilation of selected lines failed!", vim.log.levels.WARN)
    vim.cmd("botright cwindow")
    return
  else
    compiler:clean(false)
    M.viewer_view(state.pdf)
    vim.notify("Compilation of selected lines completed", vim.log.levels.INFO)
  end
end

-- Open the output window (similar to VimTeX's VimtexCompileOutput).
function M.output()
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  if not vim.b.typst_compiler.output or vim.fn.filereadable(vim.b.typst_compiler.output) == 0 then
    vim.notify("No output exists!", vim.log.levels.WARN)
    return
  end
  if M.output_window_open() then
    vim.cmd("wincmd p")
    return
  else
    M.output_factory.create(vim.b.typst_compiler.output)
  end
end

--------------------------------------------------------------------------------
-- Stop/clean/status functions
--------------------------------------------------------------------------------

function M.stop()
  if not vim.b.typst_compiler or not M.is_running() then
    vim.notify("No compiler process to stop", vim.log.levels.WARN)
    return
  end
  M.stop_process()
  vim.notify("Compiler stopped (" .. vim.b.typst_compiler.base .. ")", vim.log.levels.INFO)
end

function M.stop_all()
  for _, state in ipairs(M.get_all_states()) do
    if state.compiler and state.compiler.enabled and state.compiler:is_running() then
      state.compiler:stop()
      vim.notify("Compiler stopped (" .. state.compiler.file_info.target_basename .. ")", vim.log.levels.INFO)
    end
  end
end

function M.clean(full)
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  local restart = M.is_running()
  if restart then
    M.stop()
  end
  M.clean_files(full)
  vim.wait(100)
  M.remove_dirs()
  vim.notify("Compiler clean finished" .. (full and " (full)" or ""), vim.log.levels.INFO)
  if restart then
    M.silence_next_callback = true
    M.start()
  end
end

function M.status(detailed)
  if detailed then
    local running = {}
    for _, state in ipairs(M.get_all_states()) do
      if state.compiler and state.compiler:is_running() then
        local name = state.compiler.file_info.target_basename
        if #name >= vim.fn.winwidth(0) - 20 then
          name = "..." .. name:sub(-vim.fn.winwidth(0) + 23)
        end
        table.insert(running, string.format("%-6s %s", tostring(state.compiler:get_pid()) .. ":", name))
      end
    end
    if vim.tbl_isempty(running) then
      vim.notify("Compiler is not running!", vim.log.levels.INFO)
    else
      vim.notify("Compiler is running:\n" .. table.concat(running, "\n"), vim.log.levels.INFO)
    end
  else
    if vim.b.typst_compiler and M.is_running() then
      vim.notify("Compiler is running", vim.log.levels.INFO)
    else
      vim.notify("Compiler is not running", vim.log.levels.INFO)
    end
  end
end

--------------------------------------------------------------------------------
-- Starting the compiler
--------------------------------------------------------------------------------

-- Start the compiler process.
-- If the second argument (cont) is false, then run in single-shot mode.
function M.start(args, cont)
  if not vim.b.typst_compiler or not vim.b.typst_compiler.enabled then
    return
  end
  if M.is_running() then
    vim.notify("Compiler already running for " .. vim.b.typst_compiler.base, vim.log.levels.WARN)
    return
  end
  local continuous = (cont == nil) and M.config.continuous or cont
  local compiler = M.init_compiler({
    file_info = {
      root = vim.b.typst_compiler.root,
      target = vim.b.typst_compiler.tex,
      target_name = vim.b.typst_compiler.name,
      target_basename = vim.b.typst_compiler.base,
      jobname = vim.b.typst_compiler.name,
    },
    out_dir = M.config.out_dir,
    continuous = continuous,
    callback = M.config.callback,
  })
  vim.b.typst_compiler.compiler = compiler
  compiler:start(args)
  if not M.config.silent then
    if compiler.continuous then
      vim.notify("Compiler started in continuous mode", vim.log.levels.INFO)
    else
      vim.notify("Compiler started in background!", vim.log.levels.INFO)
    end
  end
  vim.cmd("redraw")
end

--------------------------------------------------------------------------------
-- Helper stubs (to be extended as needed)
--------------------------------------------------------------------------------

function M.is_running()
  if vim.b.typst_compiler and vim.b.typst_compiler.compiler then
    return vim.b.typst_compiler.compiler:is_running()
  end
  return false
end

function M.stop_process()
  if vim.b.typst_compiler and vim.b.typst_compiler.compiler then
    vim.b.typst_compiler.compiler:stop()
  end
end

function M.clean_files(full)
  if vim.b.typst_compiler and vim.b.typst_compiler.compiler then
    vim.b.typst_compiler.compiler:clean(full)
  end
end

function M.remove_dirs()
  if vim.b.typst_compiler and vim.b.typst_compiler.compiler then
    vim.b.typst_compiler.compiler:remove_dirs()
  end
end

function M.qf_open()
  -- Stub: In a full implementation, parse and open the quickfix list with errors.
end

function M.qf_inquire(texfile)
  -- Stub: Return true if errors exist.
  return false
end

function M.viewer_view(pdf)
  if M.config.pdf_viewer_cmd then
    os.execute(string.format(M.config.pdf_viewer_cmd, pdf))
  else
    vim.notify("No PDF viewer command configured", vim.log.levels.WARN)
  end
end

function M.get_all_states()
  if vim.b.typst_compiler then
    return { vim.b.typst_compiler }
  end
  return {}
end

--------------------------------------------------------------------------------
-- Compiler abstraction (the core)
-- Mimicking s:init_compiler() from vimtex.
--------------------------------------------------------------------------------

function M.init_compiler(options)
  local method = vim.g.typst_compiler_method or "typst"
  if method ~= "typst" then
    vim.notify("Invalid compiler method for Typst: " .. method, vim.log.levels.WARN)
    method = "typst"
  end
  local compiler = {}
  compiler.file_info = options.file_info or {}
  compiler.out_dir = options.out_dir or ""
  compiler.continuous = options.continuous or false
  compiler.callback_enabled = options.callback
  compiler.job_id = nil

  function compiler:start(args)
    local source = vim.fn.expand("%:p")
    local pdf = vim.fn.expand("%:r") .. ".pdf"
    local cmd = string.format(M.config.compile_cmd, source, pdf)
    if args and #args > 0 then
      cmd = cmd .. " " .. table.concat(args, " ")
    end
    vim.notify("Starting Typst compiler:\n" .. cmd, vim.log.levels.INFO)
    self.job_id = vim.fn.jobstart(cmd, {
      stdout_buffered = true,
      stderr_buffered = true,
      on_exit = function(jid, exit_code, event_type)
        if exit_code == 0 then
          if self.callback_enabled then
            M.callback(2)
          end
          -- NEW: Invoke the viewer callback to open or update the PDF.
          require("user.typst_viewer").viewer_compiler_callback(pdf)
        else
          if self.callback_enabled then
            M.callback(3)
          end
        end
      end,
      on_stdout = function(jid, data, event_type)
        if data then
          for _, line in ipairs(data) do
            if line and line ~= "" then
              vim.schedule(function()
                print(line)
              end)
            end
          end
        end
      end,
      on_stderr = function(jid, data, event_type)
        if data then
          for _, line in ipairs(data) do
            if line and line ~= "" then
              vim.schedule(function()
                print("Error: " .. line)
              end)
            end
          end
        end
      end,
    })
  end

  function compiler:stop()
    if self.job_id and self.job_id > 0 then
      vim.fn.jobstop(self.job_id)
      self.job_id = nil
    end
  end

  function compiler:is_running()
    if self.job_id then
      return vim.fn.jobwait({ self.job_id }, 0)[1] == -1
    end
    return false
  end

  function compiler:clean(full)
    vim.notify("Cleaning auxiliary files" .. (full and " (full)" or ""), vim.log.levels.INFO)
    -- Implement file cleaning as needed.
  end

  function compiler:remove_dirs()
    -- Implement removal of output directories if required.
  end

  function compiler:wait()
    if self.job_id then
      vim.fn.jobwait({ self.job_id }, 5000)
    end
  end

  -- (Optional) get_pid() method for status reporting.
  function compiler:get_pid()
    return self.job_id or 0
  end

  return compiler
end

--------------------------------------------------------------------------------
-- Output window factory (mimicking vimtex's s:output_factory)
--------------------------------------------------------------------------------

local output = {}

function output.create(file)
  vim.cmd("split " .. file)
  vim.cmd("setlocal autoread nomodifiable bufhidden=wipe")
  vim.keymap.set("n", "q", ":bwipeout<CR>", { buffer = true, silent = true })
  output.name = file
  output.ftime = -1
  output.paused = false
  output.bufnr = vim.fn.bufnr("%")
  output.winnr = vim.fn.bufwinnr("%")
  output.timer = vim.uv.new_timer()
  output.timer:start(
    100,
    100,
    vim.schedule_wrap(function()
      output.update()
    end)
  )
  vim.cmd(
    "augroup typst_output_window | autocmd! | "
      .. "autocmd BufDelete <buffer> lua require'user.typst_compiler'.output_destroy() | "
      .. "autocmd BufEnter * lua require'user.typst_compiler'.output_update() | augroup END"
  )
end

function output.update()
  if output.paused then
    return
  end
  local ftime = vim.fn.getftime(output.name)
  if output.ftime >= ftime then
    return
  end
  output.ftime = ftime
  vim.cmd("edit")
  vim.cmd("redraw")
end

function output.pause()
  output.paused = true
end

function output.resume()
  output.paused = false
end

function output.destroy()
  if output.timer then
    output.timer:stop()
    output.timer:close()
    output.timer = nil
  end
  vim.cmd("augroup! typst_output_window")
  output = {}
end

M.output_factory = output

--------------------------------------------------------------------------------
-- Autocommands to clean up on exit
--------------------------------------------------------------------------------

vim.cmd([[
  augroup typst_compiler_cleanup
    autocmd!
    autocmd VimLeave * lua require("user.typst_compiler").stop_all()
  augroup END
]])

--------------------------------------------------------------------------------
-- Expose a toggle function for continuous compilation.
--------------------------------------------------------------------------------

function M.toggle_continuous()
  if not vim.b.typst_compiler then
    init_buffer_state()
  end
  if not M.continuous_enabled then
    vim.api.nvim_create_augroup("TypstContinuousCompile", { clear = true })
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = "TypstContinuousCompile",
      pattern = M.config.file_pattern,
      callback = function()
        M.compile()
      end,
    })
    M.continuous_enabled = true
    vim.notify("Enabled continuous Typst compilation", vim.log.levels.INFO)
    M.compile()
  else
    vim.cmd("augroup TypstContinuousCompile | autocmd! | augroup END")
    M.continuous_enabled = false
    vim.notify("Disabled continuous Typst compilation", vim.log.levels.INFO)
  end
end

--------------------------------------------------------------------------------
-- Setup function: call this in your config.
--------------------------------------------------------------------------------

function M.setup(user_config)
  if user_config then
    M.config = vim.tbl_deep_extend("force", M.config, user_config)
  end
  vim.g.typst_compiler_enabled = true
  M.continuous_enabled = false
  M.init_buffer()
  vim.notify("Typst compiler module loaded", vim.log.levels.INFO)
  -- Map the toggle command to <localleader>ll if not already mapped.
  vim.api.nvim_set_keymap("n", "<localleader>ll", ":TypstToggleCompile<CR>", { noremap = true, silent = true })
  vim.api.nvim_create_user_command("TypstToggleCompile", function()
    M.toggle_continuous()
  end, {})
end

return M
