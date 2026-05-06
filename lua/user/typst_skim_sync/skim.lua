local M = {}

---Escape a string for embedding inside a single-quoted shell argument.
---Replaces ' with '\'' (close, escape, reopen).
---@param s string
---@return string
local function shell_squote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

---Pure: build the JXA snippet that opens (or reverts) a PDF.
---@param pdf_path string
---@return string
function M._build_open_pdf_js(pdf_path)
  return string.format(
    [[var app = Application("Skim"); var p = Path(%q); ]] ..
    [[try { var d = app.documents.whose({ file: { _equals: p } }); ]] ..
    [[if (d.length > 0) app.revert(d); } catch (e) {}; app.open(p);]],
    pdf_path
  )
end

---Pure: build the JXA snippet that navigates to (page, x, y).
---@param pdf_path string
---@param page integer 1-based
---@param x number pt
---@param y number pt
---@return string
function M._build_goto_js(pdf_path, page, x, y)
  local idx = page - 1
  return string.format(
    [[var app = Application("Skim"); var p = Path(%q); ]] ..
    [[var docs = app.documents.whose({ file: { _equals: p } }); ]] ..
    [[if (docs.length === 0) { app.open(p); docs = app.documents.whose({ file: { _equals: p } }); } ]] ..
    [[var doc = docs[0]; doc.go({ to: doc.pages[%d], at: { x: %s, y: %s } });]],
    pdf_path, idx, tostring(x), tostring(y)
  )
end

---Run a JXA snippet via osascript. Returns true on success.
local function run_jxa(js)
  local cmd = "osascript -l JavaScript -e " .. shell_squote(js)
  vim.fn.system(cmd)
  return vim.v.shell_error == 0
end

---@return boolean
function M.is_installed()
  vim.fn.system("osascript -l JavaScript -e 'Application(\"Skim\").id()'")
  return vim.v.shell_error == 0
end

---@param pdf_path string
function M.open_pdf(pdf_path)
  run_jxa(M._build_open_pdf_js(pdf_path))
end

---@param pdf_path string
---@param page integer
---@param x number
---@param y number
function M.goto(pdf_path, page, x, y)
  run_jxa(M._build_goto_js(pdf_path, page, x, y))
end

return M
