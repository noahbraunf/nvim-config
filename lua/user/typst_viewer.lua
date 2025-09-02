-- File: lua/user/typst_viewer.lua
--
-- This module implements a Skim viewer interface for Typst.
-- It is adapted from vimtex’s skim.vim but written in Lua.
--
-- The module builds an osascript command (using JavaScript) to:
--   • create a Skim Application object,
--   • get a Path object for the given PDF file,
--   • if a document is already open, revert it,
--   • (if requested) open the file and activate Skim, and
--   • (if requested) synchronize Skim’s view (jumping to the current source line).
--
-- Configuration options are defined in M.config.
--
-- Usage example (from your LazyVim config, in a Typst file):
--   require("user.typst_viewer").setup({
--     pdf_viewer = "Skim",              -- viewer name; currently only Skim is supported
--     automatic  = true,                -- automatically open the PDF after compile callback
--     sync       = true,                -- synchronize (inverse search) on compile callback
--     activate   = true,                -- bring Skim to foreground when opening
--     reading_bar = false,              -- optionally show a reading bar
--     no_select   = false,              -- optionally disable selection in Skim
--   })
--
-- Then, in your compiler callback (or elsewhere), call:
--   require("user.typst_viewer").viewer_compiler_callback(pdf_outfile)
--
-- Maintainer: Your Name (inspired by VimTeX’s skim.vim by Karl Yngve Lervåg)

local M = {}

-- Default configuration for the viewer.
M.config = {
  name = "Skim", -- Currently hard-coded to Skim
  automatic = true, -- When triggered by the compiler callback, open automatically.
  sync = true, -- Also perform inverse search syncing.
  activate = true, -- Bring Skim to the foreground after opening.
  reading_bar = false, -- Optional: show a reading bar.
  no_select = false, -- Optional: do not force selection in the viewer.
}

--- Setup function.
-- Optionally merge user_config into the defaults.
function M.setup(user_config)
  if user_config then
    M.config = vim.tbl_deep_extend("force", M.config, user_config)
  end
  vim.notify("Typst viewer module loaded (Skim)", vim.log.levels.INFO)
end

--- Create a new viewer object.
-- (Here, simply return the configuration table.)
function M.viewer_new()
  return M.config
end

--- Check that Skim is installed.
-- Uses osascript to query the Skim bundle ID.
-- @return boolean true if Skim is installed, false otherwise.
function M.viewer_check()
  local output = vim.fn.system("osascript -l JavaScript -e 'Application(\"Skim\").id()'")
  if not output:match("net%.sourceforge%.skim%-app") then
    vim.notify("Skim is not installed!", vim.log.levels.ERROR)
    return false
  end
  return true
end

--- Helper: Construct the osascript command to control Skim.
-- This function mimics vimtex's s:make_cmd_view().
-- @param outfile string: full path to the PDF file.
-- @param open boolean: if true, instruct Skim to open the file.
-- @param sync boolean: if true, perform inverse search sync.
-- @return string, the command line to execute.
local function make_cmd_view(outfile, open, sync)
  local script = {}
  table.insert(script, 'var app = Application("Skim");')
  table.insert(script, 'var theFile = Path("' .. outfile .. '");')
  table.insert(script, "try { var theDocs = app.documents.whose({ file: { _equals: theFile } });")
  table.insert(script, "if (theDocs.length > 0) app.revert(theDocs); }")
  table.insert(script, "catch (e) {} ;")

  if open then
    table.insert(script, "app.open(theFile);")
    if M.config.activate then
      table.insert(script, "app.activate();")
    end
  end

  if sync then
    local cur_line = vim.fn.line(".") - 1 -- JavaScript arrays are 0-indexed.
    local cur_file = vim.fn.expand("%:p")
    local sync_cmd = "app.documents[0].go({ to: app.texLines[" .. cur_line .. '], from: Path("' .. cur_file .. '")'
    if M.config.reading_bar then
      sync_cmd = sync_cmd .. ", showingReadingBar: true"
    end
    if M.config.no_select then
      sync_cmd = sync_cmd .. ", selecting: false"
    end
    sync_cmd = sync_cmd .. " });"
    table.insert(script, sync_cmd)
  end

  local final_script = table.concat(script, " ")
  return string.format("osascript -l JavaScript -e '%s'", final_script)
end
M.make_cmd_view = make_cmd_view

--- Start or update Skim with the given output file.
-- Executes the osascript command to open (or revert) Skim.
-- @param outfile string: full path to the PDF.
function M.viewer_start(outfile)
  if not M.viewer_check() then
    return
  end
  local cmd = make_cmd_view(outfile, true, true)
  vim.notify("Starting Skim viewer...", vim.log.levels.INFO)
  vim.fn.jobstart(cmd, { detach = true })
end

--- Compiler callback for the viewer.
-- To be called by the Typst compiler after a successful compilation.
-- It uses configuration flags to decide whether to open (if not already open)
-- and to sync Skim’s view to the current source position.
-- @param outfile string: full path to the compiled PDF.
function M.viewer_compiler_callback(outfile)
  if not M.viewer_check() then
    return
  end
  local open_flag = M.config.automatic -- Open automatically if enabled.
  local sync_flag = M.config.sync
  local cmd = make_cmd_view(outfile, open_flag, sync_flag)
  vim.notify("Running Skim callback command...", vim.log.levels.INFO)
  vim.fn.jobstart(cmd, { detach = true })
  vim.b.typst_viewer_started = true
end

return M
