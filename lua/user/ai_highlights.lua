local M = {}

local function apply()
  -- Reuse the current theme; CursorTab's own defaults assume a dark background.
  for name, target in pairs({
    CursorTabAddition = "DiffAdd",
    CursorTabDeletion = "DiffDelete",
    CursorTabModification = "DiffChange",
    -- Special is easier to read than zenwritten's faint Comment group.
    CursorTabCompletion = "Special",
    CursorTabJumpSymbol = "DiagnosticInfo",
    CursorTabJumpText = "Cursor",
  }) do
    vim.api.nvim_set_hl(0, name, { link = target })
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("user_ai_highlights", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = apply })
  apply()
end

return M
