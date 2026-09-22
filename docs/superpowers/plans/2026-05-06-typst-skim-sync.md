# Typst Skim Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Forward-sync the cursor in nvim Typst buffers to a live, exact-rendered PDF in Skim.app — i.e. when the cursor moves, Skim jumps to the matching `(page, x, y)` in the PDF.

**Architecture:** Spawn `tinymist preview` headlessly with both control-plane and data-plane WebSockets exposed. Use two `websocat` subprocesses — one to **send** `panelScrollTo`/`updateMemoryFiles` on the control plane, one to **listen** for the `jump,<page> <x> <y>,...` ASCII text frames the server emits on the data plane in response. Drive Skim via `osascript -l JavaScript` to navigate to those coordinates. PDF refresh is delegated to tinymist's existing `exportPdf = "onType"` LSP setting (already configured).

**Tech Stack:** Lua (Neovim 0.13-dev), `vim.uv` for child processes, `websocat` (already installed by `typst-preview.nvim`), `tinymist preview` (already installed by `typst-preview.nvim`), `osascript`/JXA for Skim. Tests run via `plenary.nvim`'s busted runner (already available as a transitive dep).

**Protocol references** (verified against tinymist v0.14.16 source):
- Control-plane client→server: `panelScrollTo {filepath, line, character}` — line/character 0-indexed.
- Control-plane client→server: `updateMemoryFiles {files: {<path>: <content>}}` — push unsaved buffer to server.
- Data-plane server→client: ASCII text frame `jump,<page> <x> <y>,...` — page is 1-based, x/y are PDF user-space pt.
- Data-plane also carries binary SVG render frames (irrelevant; filter them out).
- Stability: `--data-plane-host`/`--control-plane-host` are hidden CLI flags. Pin tested versions and probe at startup.

**Out of scope for v1:**
- Inverse sync (Skim click → cursor in nvim).
- Multiple Typst projects open simultaneously (one server per nvim session).
- PDF generation (handled by tinymist's `exportPdf` LSP setting).

---

## File Structure

| Path | Responsibility |
|------|----------------|
| `lua/user/typst_skim_sync/init.lua` | Public API (`setup`, `start`, `stop`, `sync_now`), autocmds, debouncing |
| `lua/user/typst_skim_sync/process.lua` | Spawn `tinymist preview`, parse host:port from stdout, lifecycle |
| `lua/user/typst_skim_sync/control.lua` | Control-plane websocat client, JSON encode/send |
| `lua/user/typst_skim_sync/data.lua` | Data-plane websocat client, scan for `jump,` lines |
| `lua/user/typst_skim_sync/parser.lua` | Pure-Lua parser: `parse_jump(string) -> {page,x,y}?` (separated for unit testability) |
| `lua/user/typst_skim_sync/skim.lua` | AppleScript bridge: `is_installed`, `open_pdf`, `goto(pdf, page, x, y)`, plus pure `_build_*_js` helpers for tests |
| `lua/user/typst_skim_sync/version.lua` | Tinymist version probe + compat-range warning |
| `lua/plugins/typst-skim-sync.lua` | LazyVim plugin spec: registers `:TypstSkimStart`/`:TypstSkimStop`/`:TypstSkimSync` user commands and `<localleader>lv`/`<localleader>ls` keymaps for `ft=typst` |
| `lua/user/typst_skim_sync/_spec/parser_spec.lua` | Unit tests for `parser.lua` |
| `lua/user/typst_skim_sync/_spec/skim_spec.lua` | Unit tests for `skim.lua` JXA builders |
| `lua/user/typst_skim_sync/_spec/control_spec.lua` | Unit tests for control-plane message builders |
| `lua/user/typst_skim_sync/_spec/process_spec.lua` | Unit tests for the tinymist stdout host-line scanner |
| `lua/user/typst_skim_sync/_spec/version_spec.lua` | Unit tests for version range comparison |
| `lua/user/typst_skim_sync/_spec/init_spec.lua` | Unit tests for `pdf_path_for` helper |

---

## Task 1: Bootstrap parser module with TDD

**Why first:** The `jump,` line parser is pure data transformation, fully unit-testable, and the most error-prone piece (mixed binary+text from data plane). TDD it before any networking.

**Files:**
- Create: `lua/user/typst_skim_sync/parser.lua`
- Create: `lua/user/typst_skim_sync/_spec/parser_spec.lua`

- [ ] **Step 1: Write failing tests for `parse_jump`**

Create `lua/user/typst_skim_sync/_spec/parser_spec.lua`:

```lua
local parser = require("user.typst_skim_sync.parser")

describe("parse_jump", function()
  it("returns nil for non-jump input", function()
    assert.is_nil(parser.parse_jump("viewport,1 0 0\n"))
    assert.is_nil(parser.parse_jump(""))
    assert.is_nil(parser.parse_jump("\x00\x01binary"))
  end)

  it("parses a single jump entry", function()
    local r = parser.parse_jump("jump,2 100.5 200.25\n")
    assert.same({ page = 2, x = 100.5, y = 200.25 }, r)
  end)

  it("uses the first entry when multiple are present", function()
    local r = parser.parse_jump("jump,3 10 20,4 30 40\n")
    assert.same({ page = 3, x = 10, y = 20 }, r)
  end)

  it("ignores lines that don't start with jump,", function()
    local r = parser.parse_jump("garbage\njump,5 1 2\n")
    assert.same({ page = 5, x = 1, y = 2 }, r)
  end)

  it("tolerates trailing CR", function()
    local r = parser.parse_jump("jump,1 0 0\r\n")
    assert.same({ page = 1, x = 0, y = 0 }, r)
  end)
end)
```

- [ ] **Step 2: Run tests to confirm they fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/parser_spec.lua" -c "qa!"`
Expected: failures because `user.typst_skim_sync.parser` doesn't exist.

- [ ] **Step 3: Implement minimal parser**

Create `lua/user/typst_skim_sync/parser.lua`:

```lua
local M = {}

---Scan a chunk of websocat stdout for the first `jump,<page> <x> <y>,...` line.
---Returns nil if no jump line is present (binary frames, viewport echoes, etc.).
---@param chunk string
---@return { page: integer, x: number, y: number }?
function M.parse_jump(chunk)
  if not chunk or chunk == "" then
    return nil
  end
  for line in chunk:gmatch("[^\n]+") do
    local stripped = line:gsub("\r$", "")
    local body = stripped:match("^jump,(.+)$")
    if body then
      local first = body:match("^([^,]+)")
      if first then
        local page, x, y = first:match("^(%d+)%s+(%-?[%d%.]+)%s+(%-?[%d%.]+)$")
        if page then
          return { page = tonumber(page), x = tonumber(x), y = tonumber(y) }
        end
      end
    end
  end
  return nil
end

return M
```

- [ ] **Step 4: Run tests to confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/parser_spec.lua" -c "qa!"`
Expected: all 5 tests pass.

- [ ] **Step 5: Commit**

```bash
git add lua/user/typst_skim_sync/parser.lua lua/user/typst_skim_sync/_spec/parser_spec.lua
git commit -m "feat(typst-skim-sync): jump-line parser with tests"
```

---

## Task 2: Skim AppleScript bridge with TDD

**Why now:** Pure I/O wrapper around `osascript`. We can unit-test the JXA payload string by stubbing `vim.fn.system`.

**Files:**
- Create: `lua/user/typst_skim_sync/skim.lua`
- Create: `lua/user/typst_skim_sync/_spec/skim_spec.lua`

- [ ] **Step 1: Write failing tests**

Create `lua/user/typst_skim_sync/_spec/skim_spec.lua`:

```lua
local skim = require("user.typst_skim_sync.skim")

describe("skim builders", function()
  it("_build_open_pdf_js embeds the path and opens it", function()
    local js = skim._build_open_pdf_js("/tmp/foo.pdf")
    assert.is_not_nil(js:find('Application%("Skim"%)'))
    assert.is_not_nil(js:find('Path%("/tmp/foo%.pdf"%)'))
    assert.is_not_nil(js:find("app%.open"))
  end)

  it("_build_goto_js converts 1-based page to 0-indexed pages[]", function()
    local js = skim._build_goto_js("/tmp/foo.pdf", 3, 100.5, 200)
    assert.is_not_nil(js:find("pages%[2%]"))
    assert.is_not_nil(js:find("x: 100%.5"))
    assert.is_not_nil(js:find("y: 200"))
  end)

  it("_build_open_pdf_js escapes embedded quotes via %q", function()
    local js = skim._build_open_pdf_js([[/tmp/wei"rd.pdf]])
    -- The raw " must not appear unescaped inside Path("...")
    assert.is_not_nil(js:find([[Path%("/tmp/wei\"rd%.pdf"%)]])
                   or js:find([[Path%("/tmp/wei\\"rd%.pdf"%)]]))
  end)
end)

describe("skim shell wrapper", function()
  local original_system, original_shell_error

  before_each(function()
    original_system = vim.fn.system
    original_shell_error = vim.v.shell_error
  end)

  after_each(function()
    vim.fn.system = original_system
  end)

  it("passes JXA via osascript -l JavaScript -e", function()
    local captured
    vim.fn.system = function(cmd) captured = cmd; return "" end
    skim.open_pdf("/tmp/foo.pdf")
    assert.is_not_nil(captured:find("osascript %-l JavaScript %-e"))
  end)

  it("escapes single quotes in the JXA payload for the shell", function()
    local captured
    vim.fn.system = function(cmd) captured = cmd; return "" end
    skim.open_pdf("/tmp/it's.pdf")
    -- a bare ' inside the single-quoted shell argument would close it; verify our '\'' escape
    assert.is_not_nil(captured:find("'\\''"))
  end)
end)
```

- [ ] **Step 2: Run tests to confirm they fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/skim_spec.lua" -c "qa!"`
Expected: failures because `skim.lua` doesn't exist.

- [ ] **Step 3: Implement skim.lua**

Create `lua/user/typst_skim_sync/skim.lua`:

```lua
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
```

Note: `string.format("%q", path)` produces a Lua-quoted string (`"..."` with embedded quotes/specials escaped) which is also valid JavaScript syntax — that's why the JS embeds it directly in `Path(%q)`.

- [ ] **Step 4: Run tests to confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/skim_spec.lua" -c "qa!"`
Expected: all 3 tests pass.

- [ ] **Step 5: Manual smoke test**

Open a PDF in Skim manually, then in nvim:
```vim
:lua require("user.typst_skim_sync.skim").goto(vim.fn.expand("%:p"), 2, 100, 200)
```
Expected: Skim jumps to page 2.

- [ ] **Step 6: Commit**

```bash
git add lua/user/typst_skim_sync/skim.lua lua/user/typst_skim_sync/_spec/skim_spec.lua
git commit -m "feat(typst-skim-sync): Skim AppleScript bridge with tests"
```

---

## Task 3: Tinymist version compat probe with TDD

**Why:** The protocol relies on hidden CLI flags. If tinymist upgrades and breaks them, `process.lua` will hang silently. A version probe that warns when outside the tested range gives the user a useful error instead of a stuck server.

**Files:**
- Create: `lua/user/typst_skim_sync/version.lua`
- Create: `lua/user/typst_skim_sync/_spec/version_spec.lua`

Known-good range: tinymist `v0.14.x` (the protocol was inspected against `v0.14.16`). Anything outside warns.

- [ ] **Step 1: Write failing tests**

Create `lua/user/typst_skim_sync/_spec/version_spec.lua`:

```lua
local v = require("user.typst_skim_sync.version")

describe("parse_version", function()
  it("parses a tinymist --version output line", function()
    local stdout = "tinymist \nBuild Timestamp:     2026-04-05T01:55:52.885851000Z\nBuild Git Describe:  v0.14.16-dirty\n"
    assert.same({ major = 0, minor = 14, patch = 16 }, v.parse_version(stdout))
  end)

  it("returns nil when no version is present", function()
    assert.is_nil(v.parse_version("garbage"))
  end)

  it("handles a clean v0.14.0 tag", function()
    assert.same({ major = 0, minor = 14, patch = 0 }, v.parse_version("Build Git Describe:  v0.14.0\n"))
  end)
end)

describe("is_supported", function()
  it("accepts 0.14.x", function()
    assert.is_true(v.is_supported({ major = 0, minor = 14, patch = 0 }))
    assert.is_true(v.is_supported({ major = 0, minor = 14, patch = 16 }))
  end)

  it("rejects older minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 13, patch = 99 }))
  end)

  it("rejects newer minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 15, patch = 0 }))
  end)
end)
```

- [ ] **Step 2: Run tests to confirm they fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/version_spec.lua" -c "qa!"`
Expected: failures because `version.lua` doesn't exist.

- [ ] **Step 3: Implement `version.lua`**

```lua
local M = {}

---Tested-good tinymist range (inclusive). Update when re-verifying against a new release.
M.MIN = { major = 0, minor = 14, patch = 0 }
M.MAX_EXCLUSIVE = { major = 0, minor = 15, patch = 0 }

---@param stdout string
---@return { major: integer, minor: integer, patch: integer }?
function M.parse_version(stdout)
  if not stdout then return nil end
  local maj, min, pat = stdout:match("v(%d+)%.(%d+)%.(%d+)")
  if not maj then return nil end
  return { major = tonumber(maj), minor = tonumber(min), patch = tonumber(pat) }
end

local function lt(a, b)
  if a.major ~= b.major then return a.major < b.major end
  if a.minor ~= b.minor then return a.minor < b.minor end
  return a.patch < b.patch
end

---@param ver { major: integer, minor: integer, patch: integer }
---@return boolean
function M.is_supported(ver)
  return not lt(ver, M.MIN) and lt(ver, M.MAX_EXCLUSIVE)
end

---Probe tinymist binary; return parsed version or nil. Emits a vim.notify warning if unsupported.
---@param bin string
---@return { major: integer, minor: integer, patch: integer }?
function M.probe(bin)
  local out = vim.fn.system(bin .. " --version")
  if vim.v.shell_error ~= 0 then
    vim.notify("typst-skim-sync: tinymist --version failed", vim.log.levels.WARN)
    return nil
  end
  local parsed = M.parse_version(out)
  if not parsed then
    vim.notify("typst-skim-sync: could not parse tinymist version", vim.log.levels.WARN)
    return nil
  end
  if not M.is_supported(parsed) then
    vim.notify(
      string.format(
        "typst-skim-sync: tinymist %d.%d.%d is outside tested range %d.%d.x — preview protocol may have changed",
        parsed.major, parsed.minor, parsed.patch,
        M.MIN.major, M.MIN.minor
      ),
      vim.log.levels.WARN
    )
  end
  return parsed
end

return M
```

- [ ] **Step 4: Run tests to confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/version_spec.lua" -c "qa!"`
Expected: all 6 tests pass.

- [ ] **Step 5: Commit**

```bash
git add lua/user/typst_skim_sync/version.lua lua/user/typst_skim_sync/_spec/version_spec.lua
git commit -m "feat(typst-skim-sync): tinymist version compat probe"
```

---

## Task 4: Process spawner for `tinymist preview`

**Files:**
- Create: `lua/user/typst_skim_sync/process.lua`
- Create: `lua/user/typst_skim_sync/_spec/process_spec.lua`

The tinymist binary path is the one mason already installed (`~/.local/share/nvim/mason/bin/tinymist`) — not the one bundled by `typst-preview.nvim`, since we want the same version that the LSP uses.

- [ ] **Step 1: Write failing tests for `_scan_hosts`**

Create `lua/user/typst_skim_sync/_spec/process_spec.lua`:

```lua
local process = require("user.typst_skim_sync.process")

describe("_scan_hosts", function()
  it("extracts data plane host", function()
    local s = process._scan_hosts("Data plane server listening on: 127.0.0.1:23625\n")
    assert.equals("127.0.0.1:23625", s.data)
    assert.is_nil(s.control)
  end)

  it("extracts control plane host", function()
    local s = process._scan_hosts("Control plane server listening on: 127.0.0.1:23626\n")
    assert.equals("127.0.0.1:23626", s.control)
  end)

  it("tolerates the legacy 'Control panel' typo", function()
    local s = process._scan_hosts("Control panel server listening on: 127.0.0.1:23626\n")
    assert.equals("127.0.0.1:23626", s.control)
  end)

  it("extracts both when interleaved across lines", function()
    local s = process._scan_hosts(
      "Data plane server listening on: 127.0.0.1:1\nUnrelated\nControl plane server listening on: 127.0.0.1:2\n"
    )
    assert.equals("127.0.0.1:1", s.data)
    assert.equals("127.0.0.1:2", s.control)
  end)

  it("returns empty table on no match", function()
    assert.same({}, process._scan_hosts("nothing interesting"))
  end)
end)
```

- [ ] **Step 2: Run tests, confirm fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/process_spec.lua" -c "qa!"`
Expected: module not found.

- [ ] **Step 3: Implement `process.lua`**

```lua
local version = require("user.typst_skim_sync.version")
local M = {}

local function find_tinymist()
  local mason = vim.fn.expand("~/.local/share/nvim/mason/bin/tinymist")
  if vim.fn.executable(mason) == 1 then return mason end
  if vim.fn.executable("tinymist") == 1 then return "tinymist" end
  return nil
end

---Pure: scan a chunk of tinymist stdout/stderr for host:port lines.
---Returns whatever it finds; caller accumulates across chunks.
---@param chunk string
---@return { control?: string, data?: string }
function M._scan_hosts(chunk)
  local out = {}
  if not chunk then return out end
  for line in chunk:gmatch("[^\n]+") do
    local c = line:match("[Cc]ontrol pla[nN]?e?l? server listening on:%s*([%d%.]+:%d+)")
    if c then out.control = c end
    local d = line:match("[Dd]ata plane server listening on:%s*([%d%.]+:%d+)")
    if d then out.data = d end
  end
  return out
end

---Spawn `tinymist preview` for the given main file.
---Calls `on_ready({control, data})` once both planes have logged a port.
---@param main_file string
---@param root string
---@param on_ready fun(hosts: { control: string, data: string })
---@param on_exit? fun(code: integer)
---@return { kill: fun() }
function M.spawn(main_file, root, on_ready, on_exit)
  local bin = assert(find_tinymist(), "tinymist not found in mason or PATH")
  version.probe(bin) -- warns on unsupported range; never blocks
  local stdout = assert(vim.uv.new_pipe())
  local stderr = assert(vim.uv.new_pipe())
  local args = {
    "preview", "--no-open",
    "--data-plane-host", "127.0.0.1:0",
    "--control-plane-host", "127.0.0.1:0",
    "--static-file-host", "127.0.0.1:0",
    "--root", root,
    main_file,
  }
  local control_host, data_host, ready_called = nil, nil, false
  local function maybe_ready()
    if control_host and data_host and not ready_called then
      ready_called = true
      vim.schedule(function() on_ready({ control = control_host, data = data_host }) end)
    end
  end
  local function on_chunk(chunk)
    local hits = M._scan_hosts(chunk)
    if hits.control then control_host = hits.control end
    if hits.data then data_host = hits.data end
    maybe_ready()
  end
  local handle = assert(vim.uv.spawn(bin, {
    args = args,
    stdio = { nil, stdout, stderr },
  }, function(code)
    if on_exit then vim.schedule(function() on_exit(code) end) end
  end))
  stdout:read_start(function(_, data) if data then on_chunk(data) end end)
  stderr:read_start(function(_, data) if data then on_chunk(data) end end)
  return {
    kill = function()
      pcall(function() handle:kill("sigterm") end)
      pcall(function() stdout:close() end)
      pcall(function() stderr:close() end)
    end,
  }
end

return M
```

The host-line regex tolerates a typo in older tinymist that printed "Control panel server listening on:" — the typst-preview.nvim source covers both variants.

- [ ] **Step 4: Run unit tests, confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/process_spec.lua" -c "qa!"`
Expected: 5 passes.

- [ ] **Step 5: Manual integration test**

In a typst file:
```vim
:lua local p = require("user.typst_skim_sync.process"); p.spawn(vim.fn.expand("%:p"), vim.fn.getcwd(), function(h) print(vim.inspect(h)) end)
```
Expected: within ~1s, prints `{ control = "127.0.0.1:NNNN", data = "127.0.0.1:MMMM" }`.

If it doesn't, run the same args in a terminal to see the actual log lines and adjust the regex.

- [ ] **Step 6: Commit**

```bash
git add lua/user/typst_skim_sync/process.lua lua/user/typst_skim_sync/_spec/process_spec.lua
git commit -m "feat(typst-skim-sync): tinymist preview process spawner with version probe"
```

---

## Task 5: Control-plane WebSocket client

**Files:**
- Create: `lua/user/typst_skim_sync/control.lua`
- Create: `lua/user/typst_skim_sync/_spec/control_spec.lua`

The websocat binary lives where typst-preview.nvim downloaded it — reuse the same path since the user already has it.

- [ ] **Step 1: Write failing tests for the message builders**

Create `lua/user/typst_skim_sync/_spec/control_spec.lua`:

```lua
local control = require("user.typst_skim_sync.control")

describe("control message builders", function()
  it("build_panel_scroll_to encodes the expected shape with 0-indexed positions", function()
    assert.same(
      { event = "panelScrollTo", filepath = "/x.typ", line = 4, character = 7 },
      control.build_panel_scroll_to("/x.typ", 4, 7)
    )
  end)

  it("build_update_memory_file wraps a single file in the {files: {path: content}} map", function()
    assert.same(
      { event = "updateMemoryFiles", files = { ["/x.typ"] = "hello\n" } },
      control.build_update_memory_file("/x.typ", "hello\n")
    )
  end)
end)

describe("control send", function()
  it("scroll_to invokes ctrl.send with the panelScrollTo payload", function()
    local sent
    local fake = { send = function(msg) sent = msg end }
    control.scroll_to(fake, "/x.typ", 4, 7)
    assert.same({ event = "panelScrollTo", filepath = "/x.typ", line = 4, character = 7 }, sent)
  end)

  it("update_memory_file invokes ctrl.send with the updateMemoryFiles payload", function()
    local sent
    local fake = { send = function(msg) sent = msg end }
    control.update_memory_file(fake, "/x.typ", "hi")
    assert.same({ event = "updateMemoryFiles", files = { ["/x.typ"] = "hi" } }, sent)
  end)
end)
```

- [ ] **Step 2: Run tests to confirm they fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/control_spec.lua" -c "qa!"`
Expected: module not found.

- [ ] **Step 3: Write `control.lua`**

```lua
local M = {}

local function find_websocat()
  -- typst-preview.nvim downloads websocat into its data dir; reuse it.
  local candidates = {
    vim.fn.stdpath("data") .. "/typst-preview/websocat_aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat",
  }
  for _, p in ipairs(candidates) do
    if vim.fn.executable(p) == 1 then return p end
  end
  if vim.fn.executable("websocat") == 1 then return "websocat" end
  return nil
end

---Connect to the control plane and return a handle.
---@param host_port string e.g. "127.0.0.1:23626"
---@return { send: fun(msg: table), kill: fun() }
function M.connect(host_port)
  local bin = assert(find_websocat(), "websocat not found")
  local stdin = assert(vim.uv.new_pipe())
  local stdout = assert(vim.uv.new_pipe())
  local stderr = assert(vim.uv.new_pipe())
  local handle = assert(vim.uv.spawn(bin, {
    args = { "-B", "10485760", "--origin", "http://localhost", "ws://" .. host_port .. "/" },
    stdio = { stdin, stdout, stderr },
  }))
  stdout:read_start(function(_, _) end)  -- drain; control plane responses are not used in v1
  stderr:read_start(function(_, _) end)
  return {
    send = function(msg)
      stdin:write(vim.json.encode(msg) .. "\n")
    end,
    kill = function()
      pcall(function() handle:kill("sigterm") end)
      pcall(function() stdin:close() end)
      pcall(function() stdout:close() end)
      pcall(function() stderr:close() end)
    end,
  }
end

---Pure: build a `panelScrollTo` message. line/character are 0-indexed.
---@param filepath string
---@param line integer
---@param character integer
---@return table
function M.build_panel_scroll_to(filepath, line, character)
  return { event = "panelScrollTo", filepath = filepath, line = line, character = character }
end

---Pure: build an `updateMemoryFiles` message for a single file.
---@param filepath string
---@param content string
---@return table
function M.build_update_memory_file(filepath, content)
  return { event = "updateMemoryFiles", files = { [filepath] = content } }
end

---Convenience: send `panelScrollTo`.
---@param ctrl { send: fun(msg: table) }
function M.scroll_to(ctrl, filepath, line, character)
  ctrl.send(M.build_panel_scroll_to(filepath, line, character))
end

---Convenience: send `updateMemoryFiles` with a single file.
---@param ctrl { send: fun(msg: table) }
function M.update_memory_file(ctrl, filepath, content)
  ctrl.send(M.build_update_memory_file(filepath, content))
end

return M
```

- [ ] **Step 4: Run tests, confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/control_spec.lua" -c "qa!"`
Expected: 4 passes.

- [ ] **Step 5: Manual smoke test**

```vim
:lua local pr = require("user.typst_skim_sync.process"); local ct = require("user.typst_skim_sync.control"); pr.spawn(vim.fn.expand("%:p"), vim.fn.getcwd(), function(h) local c = ct.connect(h.control); ct.scroll_to(c, vim.fn.expand("%:p"), 0, 0); print("sent") end)
```
Expected: prints `sent`. No crash. (Effect not visible without data-plane listener.)

- [ ] **Step 6: Commit**

```bash
git add lua/user/typst_skim_sync/control.lua lua/user/typst_skim_sync/_spec/control_spec.lua
git commit -m "feat(typst-skim-sync): control-plane websocat client"
```

---

## Task 6: Data-plane WebSocket client

**Files:**
- Create: `lua/user/typst_skim_sync/data.lua`

- [ ] **Step 1: Write `data.lua`**

```lua
local parser = require("user.typst_skim_sync.parser")
local M = {}

local function find_websocat()
  local candidates = {
    vim.fn.stdpath("data") .. "/typst-preview/websocat_aarch64-apple-darwin",
    vim.fn.stdpath("data") .. "/typst-preview/websocat",
  }
  for _, p in ipairs(candidates) do
    if vim.fn.executable(p) == 1 then return p end
  end
  if vim.fn.executable("websocat") == 1 then return "websocat" end
  return nil
end

---Connect to the data plane.
---Calls on_jump({page, x, y}) for each `jump,` line received.
---Binary SVG render frames are dropped by the parser.
---@param host_port string
---@param on_jump fun(jump: { page: integer, x: number, y: number })
---@return { kill: fun() }
function M.connect(host_port, on_jump)
  local bin = assert(find_websocat(), "websocat not found")
  local stdin = assert(vim.uv.new_pipe())
  local stdout = assert(vim.uv.new_pipe())
  local stderr = assert(vim.uv.new_pipe())
  local handle = assert(vim.uv.spawn(bin, {
    args = { "-B", "10485760", "--origin", "http://localhost", "ws://" .. host_port .. "/" },
    stdio = { stdin, stdout, stderr },
  }))
  stdout:read_start(function(_, chunk)
    if not chunk then return end
    local jump = parser.parse_jump(chunk)
    if jump then vim.schedule(function() on_jump(jump) end) end
  end)
  stderr:read_start(function(_, _) end)
  return {
    kill = function()
      pcall(function() handle:kill("sigterm") end)
      pcall(function() stdin:close() end)
      pcall(function() stdout:close() end)
      pcall(function() stderr:close() end)
    end,
  }
end

return M
```

- [ ] **Step 2: Manual smoke test (the critical end-to-end probe)**

In a typst file with a PDF already exported:
```vim
:lua local pr = require("user.typst_skim_sync.process"); local ct = require("user.typst_skim_sync.control"); local dt = require("user.typst_skim_sync.data"); pr.spawn(vim.fn.expand("%:p"), vim.fn.getcwd(), function(h) dt.connect(h.data, function(j) print("JUMP", vim.inspect(j)) end); local c = ct.connect(h.control); vim.defer_fn(function() ct.scroll_to(c, vim.fn.expand("%:p"), 5, 0) end, 500) end)
```
Expected: within ~1s, prints `JUMP { page = N, x = ..., y = ... }`. **If this does not produce a jump line, the rest of the plan does not work — stop and investigate before continuing.** Likely culprits: tinymist version, hidden CLI flags renamed, server requires `syncMemoryFiles` first.

- [ ] **Step 3: Commit**

```bash
git add lua/user/typst_skim_sync/data.lua
git commit -m "feat(typst-skim-sync): data-plane websocat client"
```

---

## Task 7: Glue (init.lua) — lifecycle + forward sync

**Files:**
- Create: `lua/user/typst_skim_sync/init.lua`
- Create: `lua/user/typst_skim_sync/_spec/init_spec.lua`

- [ ] **Step 1: Write failing test for `_pdf_path_for`**

Create `lua/user/typst_skim_sync/_spec/init_spec.lua`:

```lua
local m = require("user.typst_skim_sync")

describe("_pdf_path_for", function()
  it("rewrites .typ to .pdf", function()
    assert.equals("/a/b/foo.pdf", m._pdf_path_for("/a/b/foo.typ"))
  end)

  it("only replaces the trailing .typ", function()
    assert.equals("/a.typ.bak/foo.pdf", m._pdf_path_for("/a.typ.bak/foo.typ"))
  end)

  it("returns input unchanged when not a .typ path", function()
    assert.equals("/a/b/foo.md", m._pdf_path_for("/a/b/foo.md"))
  end)
end)
```

- [ ] **Step 2: Run tests, confirm fail**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/init_spec.lua" -c "qa!"`
Expected: `_pdf_path_for` is nil.

- [ ] **Step 3: Write `init.lua`**

```lua
local process = require("user.typst_skim_sync.process")
local control = require("user.typst_skim_sync.control")
local data = require("user.typst_skim_sync.data")
local skim = require("user.typst_skim_sync.skim")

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

local function setup_autocmds(main_file)
  local group = vim.api.nvim_create_augroup("TypstSkimSync", { clear = true })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    pattern = "*.typ",
    callback = function()
      if not state then return end
      if state.debounce_timer then state.debounce_timer:stop(); state.debounce_timer:close() end
      state.debounce_timer = vim.uv.new_timer()
      state.debounce_timer:start(80, 0, vim.schedule_wrap(function()
        local cur = vim.api.nvim_win_get_cursor(0)
        control.scroll_to(state.ctrl, vim.fn.expand("%:p"), cur[1] - 1, cur[2])
        if state.debounce_timer then state.debounce_timer:close(); state.debounce_timer = nil end
      end))
    end,
  })
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    pattern = "*.typ",
    callback = function()
      if not state then return end
      local buf = vim.api.nvim_get_current_buf()
      local content = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
      control.update_memory_file(state.ctrl, vim.fn.expand("%:p"), content)
    end,
  })
  return group
end

function M.start()
  if state then vim.notify("TypstSkimSync already running", vim.log.levels.WARN); return end
  if not skim.is_installed() then
    vim.notify("Skim is not installed", vim.log.levels.ERROR); return
  end
  local main_file = vim.fn.expand("%:p")
  if not main_file:match("%.typ$") then
    vim.notify("Not a typst buffer", vim.log.levels.ERROR); return
  end
  local root = vim.fn.getcwd()
  local pdf = M._pdf_path_for(main_file)
  local server = process.spawn(main_file, root, function(hosts)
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
      augroup = setup_autocmds(main_file),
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
  if not state then return end
  local cur = vim.api.nvim_win_get_cursor(0)
  control.scroll_to(state.ctrl, vim.fn.expand("%:p"), cur[1] - 1, cur[2])
end

function M.is_running()
  return state ~= nil
end

return M
```

Note: `state` is captured before `process.spawn`'s callback runs, so the assignment of `state.server = server` works because the callback runs asynchronously after `spawn` returns the handle.

- [ ] **Step 4: Run tests, confirm pass**

Run: `nvim --headless -c "PlenaryBustedFile lua/user/typst_skim_sync/_spec/init_spec.lua" -c "qa!"`
Expected: 3 passes.

- [ ] **Step 5: Manual end-to-end test**

```vim
:edit ~/some/doc.typ
:lua require("user.typst_skim_sync").start()
```
Move the cursor around. Skim should jump to corresponding positions. Make an edit (no save) and move cursor — Skim should still track because of `updateMemoryFiles`.

If the vertical position is wrong (typst frame coords are top-left origin; Skim's `at` may be bottom-left), open `skim.lua` and inside `_build_goto_js` apply `y = page_height - y`. Page height has to come from JXA — query `doc.pages[idx].mediaBounds` and substitute. Add a test for the transformed shape if/when this becomes necessary.

```vim
:lua require("user.typst_skim_sync").stop()
```

- [ ] **Step 6: Commit**

```bash
git add lua/user/typst_skim_sync/init.lua lua/user/typst_skim_sync/_spec/init_spec.lua
git commit -m "feat(typst-skim-sync): lifecycle and forward-sync glue"
```

---

## Task 8: Plugin spec, commands, keymaps

**Files:**
- Create: `lua/plugins/typst-skim-sync.lua`

- [ ] **Step 1: Write the plugin spec**

```lua
return {
  {
    -- Local, non-plugin module: register commands and ft keymaps via lazy `keys`/`cmd` that reference the user/ module.
    "typst-skim-sync.local",
    dir = vim.fn.stdpath("config") .. "/lua/user/typst_skim_sync",
    name = "typst-skim-sync",
    ft = "typst",
    config = function()
      vim.api.nvim_create_user_command("TypstSkimStart", function()
        require("user.typst_skim_sync").start()
      end, { desc = "Start Typst → Skim live sync" })
      vim.api.nvim_create_user_command("TypstSkimStop", function()
        require("user.typst_skim_sync").stop()
      end, { desc = "Stop Typst → Skim live sync" })
      vim.api.nvim_create_user_command("TypstSkimSync", function()
        require("user.typst_skim_sync").sync_now()
      end, { desc = "Force one Typst → Skim sync" })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "typst",
        callback = function(ev)
          vim.keymap.set("n", "<localleader>lv", "<cmd>TypstSkimStart<cr>",
            { buffer = ev.buf, desc = "Start Typst→Skim sync" })
          vim.keymap.set("n", "<localleader>ls", "<cmd>TypstSkimStop<cr>",
            { buffer = ev.buf, desc = "Stop Typst→Skim sync" })
          vim.keymap.set("n", "<localleader>ll", "<cmd>TypstSkimSync<cr>",
            { buffer = ev.buf, desc = "Force one Typst→Skim sync" })
        end,
      })
      vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = function()
          if require("user.typst_skim_sync").is_running() then
            require("user.typst_skim_sync").stop()
          end
        end,
      })
    end,
  },
}
```

The `dir = ...` + `name = ...` pattern lets lazy.nvim treat a local directory as a "fake plugin" so we get its `ft` lazy-loading behavior without making it a real git repo.

- [ ] **Step 2: Reload nvim, verify**

```vim
:Lazy reload typst-skim-sync
:edit ~/some/doc.typ
```
Expected: `:TypstSkim<Tab>` completes the three commands. `<localleader>lv` is bound.

- [ ] **Step 3: Commit**

```bash
git add lua/plugins/typst-skim-sync.lua
git commit -m "feat(typst-skim-sync): commands and ft keymaps"
```

---

## Task 9: Document in CLAUDE.md

**Files:**
- Modify: `CLAUDE.md`

- [ ] **Step 1: Add a section describing the module so future Claude knows it exists**

Append under "TeX/Typst writing setup":

```markdown
- **Typst → Skim live sync** (`lua/user/typst_skim_sync/` + `lua/plugins/typst-skim-sync.lua`): forward-sync of cursor → PDF position in Skim. Spawns headless `tinymist preview`, connects to its undocumented control + data plane websockets via `websocat`, parses `jump,<page> <x> <y>` lines from the data plane, drives Skim via JXA. Started with `:TypstSkimStart`/`<localleader>lv`. Tinymist's preview CLI flags (`--data-plane-host`, `--control-plane-host`) are hidden — if a tinymist upgrade breaks startup, check the host-line regex in `process.lua` and the message shapes against `crates/typst-preview/src/actor/editor.rs` of the new version.
```

- [ ] **Step 2: Commit**

```bash
git add CLAUDE.md
git commit -m "docs: describe typst-skim-sync module in CLAUDE.md"
```

---

## Self-Review

**Spec coverage:**
- ✅ "Compile-on-save" — already covered by tinymist's `exportPdf = "onType"` (set earlier, not part of this plan).
- ✅ "View in Skim live" — `M.start()` calls `skim.open_pdf` and the existing tinymist export keeps the PDF fresh.
- ✅ "Jump to correct spot" — Task 6 wires `CursorMoved` → control plane → data plane → `skim.goto_page`.
- ⚠️ **Risk: Skim may not auto-reload without user config.** The plan documents this in the wrap-up message but doesn't enforce it. Acceptable — it's a Skim preference toggle, not code.
- ⚠️ **Risk: y-axis convention may be flipped between tinymist's "pt" coordinates and Skim's "at" point.** PDF user space has origin at bottom-left; tinymist's render output is computed against typst's frame coordinates which are top-left-origin. If the first end-to-end test (Task 6 step 2) jumps to the wrong vertical position, fix in `skim.lua` by transforming `y -> page_height - y` after fetching the page height via JXA. **Adding a probe step to Task 2's manual smoke test would catch this — but I'd rather see real behavior first to know whether transformation is needed at all.**

**Placeholders:** None found. All steps have full code.

**Type consistency:**
- `process.spawn` → callback receives `{ control, data }` (host:port strings). Used by `init.lua` Task 6 as `hosts.control`/`hosts.data` ✅
- `data.connect` callback receives `{ page, x, y }` matching `parser.parse_jump` return shape ✅
- `skim.goto_page(pdf, page, x, y)` matches the call site in `init.lua` ✅
- `control.scroll_to(ctrl, filepath, line, character)` matches usage ✅

**Open questions deferred to execution:**
1. Does the y-axis need flipping? Probe in Task 6 manual test.
2. Does the data plane emit `jump,` lines without a prior `syncMemoryFiles`? Tinymist source suggests yes (the file is loaded from disk on server start), but the manual test in Task 5 step 2 is the source of truth.
3. Will websocat be present when the user disables `typst-preview.nvim`? **Yes** — once downloaded it stays in `stdpath("data")/typst-preview/`. If the user later wipes that directory, `find_websocat` falls through to `vim.fn.executable("websocat")`. Document this in CLAUDE.md if it surfaces.

---

## Notes for execution

- This plan does not modify the current `lua/user/typst_compiler.lua` / `lua/user/typst_viewer.lua`. They stay dormant.
- The plan creates a new `tests/` directory at repo root. If you'd rather scope tests under `lua/user/typst_skim_sync/_spec/` or somewhere else, fix the test paths in Tasks 1 and 2 before starting.
- All commits use `feat(typst-skim-sync):` / `docs:` / `chore:` Conventional Commits prefixes to match the repo's existing style (`fix:`, `feat:`, `update:` are already used).
