local M = {
  -- Vertical breathing room above the cursor target after the y-flip.
  -- Skim's go({at: {x, y}}) puts (x, y) at the top edge of the viewport,
  -- which clips the target line (especially when source lines word-wrap in
  -- the rendered PDF). Bumping y up in PDF user space pulls the viewport
  -- target line down so a few rendered lines of context appear above it.
  --
  -- The value is divided by Skim's current scale factor at runtime so the
  -- on-screen offset stays consistent regardless of zoom — at 200% zoom,
  -- 60pt offset becomes 30pt in PDF space (still ~60 screen-pt visible).
  scroll_offset_pt = 60,
}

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
---x/y come from tinymist in typst frame space (top-left origin).
---Skim's `go({at})` uses PDF user space (bottom-left origin), so we
---read the page's bounds at runtime and flip y to `height - y`.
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
    [[var doc = docs[0]; var pg = doc.pages[%d]; ]] ..
    [[var b = pg.mediaBounds(); ]] ..
    [[var h = Math.abs(b.height); ]] ..
    [[var sf = 1; try { sf = doc.viewSettings().scaleFactor || 1; } catch (e) {} ]] ..
    [[var ty = Math.min(h, h - %s + (%s / sf)); ]] ..
    [[doc.go({ to: pg, at: { x: %s, y: ty } });]],
    pdf_path, idx, tostring(y), tostring(M.scroll_offset_pt), tostring(x)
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
---@return boolean
function M.open_pdf(pdf_path)
  return run_jxa(M._build_open_pdf_js(pdf_path))
end

---Jump Skim's open PDF to (page, x, y). Page is 1-based; x/y are PDF user-space pt.
---Named `goto_page` rather than `goto` because `goto` is a reserved keyword in Lua 5.2+
---(stylua/lua_ls reject `M.goto`); LuaJIT/Neovim happens to accept it but tooling does not.
---@param pdf_path string
---@param page integer
---@param x number
---@param y number
---@return boolean
function M.goto_page(pdf_path, page, x, y)
  return run_jxa(M._build_goto_js(pdf_path, page, x, y))
end

return M
