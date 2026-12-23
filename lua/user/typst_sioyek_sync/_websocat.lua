local M = {}

---Find the websocat binary. Reuses the copy that typst-preview.nvim downloads.
---Apple Silicon-specific candidates; falls through to PATH on other platforms.
---@return string?
function M.find()
  local candidates = {
    vim.fn.stdpath("data") .. "/typst-preview/websocat.aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat_aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat",
  }
  for _, p in ipairs(candidates) do
    if vim.fn.executable(p) == 1 then
      return p
    end
  end
  if vim.fn.executable("websocat") == 1 then
    return "websocat"
  end
  return nil
end

return M
